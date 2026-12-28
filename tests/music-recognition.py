"""Offline regression checks. Run with python3 -I tests/music-recognition.py."""
import importlib.util
import json
import os
from pathlib import Path
import select
import subprocess
import sys
import tempfile
import time
import unittest
from unittest.mock import patch

scripts = Path(__file__).resolve().parents[1] / "shell/scripts/musicRecognition"
sys.dont_write_bytecode = True
spec = importlib.util.spec_from_file_location("recognize", scripts / "recognize.py")
worker = importlib.util.module_from_spec(spec)
spec.loader.exec_module(worker)


class MusicRecognition(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.bin = Path(tmp.name)
        # No real recorder or network client can be launched by PATH.
        (self.bin / "python3").symlink_to(sys.executable)
        (self.bin / "dirname").symlink_to("/usr/bin/dirname")
        (self.bin / "setpriv").symlink_to("/usr/bin/setpriv")
        self.env = {"PATH": tmp.name}
        self.stub("pactl", 'case "$1" in get-default-sink) echo speakers;; get-default-source) echo mic;; esac')

    def stub(self, name, source):
        command = self.bin / name
        command.write_text("#!/bin/sh\n" + source + "\n")
        command.chmod(0o700)

    def start(self, *args):
        return subprocess.Popen([scripts / "recognize-music.sh", *args], env=self.env,
                                stdout=subprocess.PIPE, text=True, cwd=self.bin)

    def result(self, *args):
        with self.start(*args) as child:
            output, _ = child.communicate(timeout=4)
            response = json.loads(output)
            self.assertEqual(child.returncode, int("error" in response))
            return response

    def test_songrec(self):
        self.stub("songrec", """echo "$@" > args
echo '{"track":{"title":"Example","subtitle":"Band","url":"https://example.org/"}}'""")
        for source, device in (("monitor", "speakers.monitor"), ("input", "mic")):
            self.assertEqual(self.result("-i", "3", "-s", source)["track"]["title"], "Example")
            self.assertEqual((self.bin / "args").read_text().strip(),
                             f"recognize --audio-device {device} --request-interval 3 --json")

    def test_errors(self):
        self.assertIn("Install songrec", self.result()["error"])
        self.stub("songrec", "echo oops")
        self.assertIn("Unexpected", self.result()["error"])
        self.stub("pactl", "exit 1")
        self.assertIn("source", self.result()["error"])
        self.assertIn("AUDD_API_TOKEN", self.result("-p", "audd")["error"])

    def test_stop_and_timeout_reap_recorder(self):
        self.stub("songrec", "echo $$ > pid; exec /usr/bin/sleep 5")
        marker = self.bin / "pid"
        for stop in ("terminate", "kill"):  # Toggle off, then simulate a shell reload.
            marker.unlink(missing_ok=True)
            with self.start() as child:
                for _ in range(200):
                    if marker.exists() and marker.stat().st_size:
                        break
                    time.sleep(.01)
                descriptor = os.pidfd_open(int(marker.read_text()))
                self.addCleanup(os.close, descriptor)
                getattr(child, stop)()
                self.assertEqual(child.communicate(timeout=2)[0], "")
                self.assertTrue(select.select([descriptor], [], [], 1)[0], "Recorder still running")
        self.assertIn("timeout", self.result("-t", "1")["error"])
        with self.assertRaises(ProcessLookupError):
            os.kill(int((self.bin / "pid").read_text()), 0)

    @patch("http.client.HTTPSConnection")
    @patch.object(worker, "run", return_value=b"dummy bytes")
    def test_audd(self, capture, https):
        response = https.return_value.getresponse.return_value
        response.status = 200
        response.read.return_value = b'{"status":"success","result":{"artist":"Band","title":"Example","song_link":"https://example.org/"}}'
        track = worker.audd("mic", 16, "dummy token")
        self.assertEqual(track, dict(title="Example", subtitle="Band", url="https://example.org/"))
        self.assertIn("mic", capture.call_args.args)
        self.assertNotIn("dummy token", capture.call_args.args)
        https.assert_called_with("api.audd.io", timeout=16)
        method, path, body, _ = https.return_value.request.call_args.args
        self.assertEqual((method, path), ("POST", "/"))
        self.assertIn(b'name="api_token"\r\n\r\ndummy token', body)
        self.assertIn(b'name="file"', body)
        self.assertIn(b'dummy bytes', body)
        response.read.return_value = b'{"status":"error"}'
        with self.assertRaises(worker.RecognitionError):
            worker.audd("mic", 16, "dummy token")


if __name__ == "__main__":
    unittest.main()
