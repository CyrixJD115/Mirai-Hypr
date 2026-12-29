pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

/**
 * The desktop's tools for models that have no program of their own. They come
 * from `den mcp`, so permissions, checks, undo and the log are those of Den.
 */
Scope {
    id: root

    /** As the server describes them: name, description, inputSchema. */
    property list<var> tools: []
    property bool ready: false
    property int last: 0
    property var waiting: ({})
    property var starting: []

    /** Calls `then` once the tools are known, also if there are none. */
    function open(then) {
        if (root.ready) return then();
        root.starting.push(then);
        server.running = true;
    }

    /** `then(text, failed)` gets what the tool says. */
    function call(name: string, args: var, then: var) {
        root.ask("tools/call", { "name": name, "arguments": args ?? {} }, (result, error) => {
            const text = error ?? (result.content ?? []).map(part => part.text ?? "").join("\n");
            then(text, error !== undefined || result.isError === true);
        });
    }

    /** Nobody waits any more; Den must not act on a late yes either. */
    function cancel() {
        for (const id in root.waiting)
            server.write(JSON.stringify({ "jsonrpc": "2.0", "method": "notifications/cancelled", "params": { "requestId": Number(id) } }) + "\n");
        root.waiting = {};
    }

    function ask(method: string, params: var, then: var) {
        if (!server.running) return then(undefined, "Den's tools are not running");
        const id = ++root.last;
        root.waiting[id] = then;
        server.write(JSON.stringify({ "jsonrpc": "2.0", "id": id, "method": method, "params": params }) + "\n");
    }

    function begin() {
        root.ready = server.running;
        const all = root.starting;
        root.starting = [];
        all.forEach(then => then());
    }

    Process {
        id: server
        command: ["den", "mcp"]
        environment: ({ "DEN_AGENT": "Sidebar chat" })
        stdinEnabled: true
        onStarted: root.ask("initialize", { "protocolVersion": "2025-06-18", "clientInfo": { "name": "sidebar", "version": "1" }, "capabilities": {} }, () => {
            root.ask("tools/list", {}, result => {
                // These models only get words back.
                root.tools = (result?.tools ?? []).filter(tool => tool.name !== "take_picture");
                root.begin();
            });
        })
        stdout: SplitParser {
            onRead: line => {
                try {
                    const answer = JSON.parse(line);
                    const then = root.waiting[answer.id];
                    delete root.waiting[answer.id];
                    if (then) then(answer.result ?? {}, answer.error?.message);
                } catch (e) {
                    console.log("[AI] Den's tools:", e);
                }
            }
        }
        onExited: {
            root.ready = false;
            const all = Object.values(root.waiting);
            root.waiting = {};
            all.forEach(then => then(undefined, "Den's tools ended"));
            if (root.starting.length > 0) root.begin();
        }
    }
}
