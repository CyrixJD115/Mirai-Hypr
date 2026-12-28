"""Identify one song. Emit one JSON response and keep all audio in memory."""
import argparse
import json
import os
import shutil
import signal
import subprocess
import sys


class RecognitionError(Exception):
    pass


def run(*args):
    if not shutil.which(args[0]):
        raise RecognitionError(f"Install {args[0]} to identify music.")
    # Quickshell can kill this helper without SIGTERM on reload. Have the
    # kernel stop the recorder too, even if the helper can't run cleanup.
    command = ["setpriv", "--pdeathsig", "KILL", *args]
    try:
        return subprocess.run(command, check=True, stdout=subprocess.PIPE,
                              stderr=subprocess.DEVNULL).stdout
    except FileNotFoundError:
        raise RecognitionError("Install util-linux (setpriv) to identify music.") from None
    except subprocess.CalledProcessError:
        if args[0] == "songrec":
            raise RecognitionError("SongRec failed. Check the audio source and connection.") from None
        raise RecognitionError("Can't read the selected audio source.") from None


def source_device(source):
    monitor = source == "monitor"
    name = run("pactl", "get-default-sink" if monitor else "get-default-source").decode().strip()
    if not name or (not monitor and name.endswith(".monitor")):
        raise RecognitionError("Choose an available audio input or output.")
    return name + ".monitor" if monitor else name


def audd(device, duration, token):
    import http.client
    import secrets

    # Reserve time for the request. Only this explicit provider sends an audio clip.
    seconds = min(10, max(1, duration - 4))
    clip = run("ffmpeg", "-nostdin", "-f", "pulse", "-i", device, "-t", str(seconds),
               "-ac", "1", "-ar", "22050", "-f", "mp3", "pipe:1")
    if not clip:
        raise RecognitionError("No audio captured from this source.")

    boundary = secrets.token_hex(16)
    body = (f'--{boundary}\r\nContent-Disposition: form-data; name="api_token"\r\n\r\n'
            f'{token}\r\n--{boundary}\r\nContent-Disposition: form-data; name="file"; '
            'filename="clip.mp3"\r\nContent-Type: audio/mpeg\r\n\r\n').encode()
    body += clip + f'\r\n--{boundary}--\r\n'.encode()
    connection = http.client.HTTPSConnection("api.audd.io", timeout=duration)
    try:
        connection.request("POST", "/", body, {"Content-Type": f"multipart/form-data; boundary={boundary}"})
        response = connection.getresponse()
        if response.status != 200:
            raise RecognitionError(f"AudD request failed (HTTP {response.status}).")
        payload = json.load(response)
    except (OSError, http.client.HTTPException):
        raise RecognitionError("Couldn't reach AudD. Check your connection.") from None
    finally:
        connection.close()

    if payload.get("status") != "success":
        raise RecognitionError("AudD rejected the clip. Check the token and quota.")
    result = payload.get("result") or {}
    return {"title": result.get("title"), "subtitle": result.get("artist"), "url": result.get("song_link")}


def recognize(args):
    # Keep the token out of command lines and child environments.
    token = os.environ.pop("AUDD_API_TOKEN", "").strip()
    if args.provider == "audd" and not token:
        raise RecognitionError("Set AUDD_API_TOKEN to use AudD.")
    device = source_device(args.source)
    if args.provider == "audd":
        track = audd(device, args.timeout, token)
    else:
        # Single-shot mode waits for a match without claiming a new MPRIS player.
        payload = run("songrec", "recognize", "--audio-device", device,
                      "--request-interval", str(args.interval), "--json")
        track = json.loads(payload).get("track") or {}
    if not track.get("title"):
        raise RecognitionError("No match. Try another section of the song.")
    return {"track": {field: track.get(field) or "" for field in ("title", "subtitle", "url")}}


def stop(signum, _frame):
    # Raising inside subprocess.run kills and reaps the active audio client.
    if signum == signal.SIGALRM:
        raise RecognitionError("No match before timeout. Check the source or try again.")
    raise SystemExit(128 + signum)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("-p", "--provider", choices=["songrec", "audd"], default="songrec")
    parser.add_argument("-s", "--source", choices=["monitor", "input"], default="monitor")
    parser.add_argument("-i", "--interval", type=int, default=2)
    parser.add_argument("-t", "--timeout", type=int, default=30)
    args = parser.parse_args()
    if args.interval < 1 or not 1 <= args.timeout <= 3600:
        parser.error("Expected positive interval and timeout of 1–3600 seconds.")

    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGALRM, stop)
    signal.alarm(args.timeout)
    try:
        response = recognize(args)
    except RecognitionError as error:
        response = {"error": str(error)}
    except (ValueError, AttributeError):
        response = {"error": "Unexpected music recognition response."}
    finally:
        signal.alarm(0)
    print(json.dumps(response))
    return int("error" in response)


if __name__ == "__main__":
    sys.exit(main())
