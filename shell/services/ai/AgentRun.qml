import QtQuick
import Quickshell.Io

/**
 * One turn with an agent that has a program of its own (Claude Code, Codex,
 * ZCode, opencode, Hermes). `den agent run` starts it, limits it and hands it the desktop.
 */
Process {
    id: root

    property string task: ""
    property bool ended: false

    signal begun(session: string)
    signal said(words: string)
    signal used(tool: string)
    signal done(ok: bool, words: string)

    function go(engine: string, trust: string, model: string, session: string, words: string) {
        root.task = words;
        root.ended = false;
        root.command = ["den", "agent", "run", "--json", "--as", `Sidebar ${engine}`, "--with", engine, "--trust", trust, "--minutes", "30",
            ...(model.length > 0 ? ["--model", model] : []), ...(session.length > 0 ? ["--resume", session] : []), "-"];
        root.stdinEnabled = true;
        root.running = true;
    }

    // Through standard input: a list of processes is no place for a chat.
    onStarted: {
        root.write(root.task);
        root.stdinEnabled = false;
    }
    stdout: SplitParser {
        onRead: line => {
            try {
                const told = JSON.parse(line);
                if (told.is === "start") root.begun(told.session);
                else if (told.is === "say") root.said(told.words);
                else if (told.is === "tool") root.used(told.name);
                else if (told.is === "end") {
                    root.ended = true;
                    root.done(told.ok, told.words);
                }
            } catch (e) {
                console.log("[AI] Agent:", e);
            }
        }
    }
    onExited: if (!root.ended) root.done(false, "stopped")
}
