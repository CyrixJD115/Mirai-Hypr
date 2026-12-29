/** Mistral speaks the same as OpenAI, but takes only its own kind of call ids and one order. */
OpenAiApiStrategy {
    /** Nine letters or digits, the same ones each time. */
    function shortId(id) {
        if (/^[a-zA-Z0-9]{9}$/.test(id)) return id;
        let hash = 0;
        for (const c of String(id)) hash = (hash * 31 + c.charCodeAt(0)) % 78364164096; // 36 ** 7
        return `id${hash.toString(36).padStart(7, "0")}`;
    }

    function tidy(messages) {
        const all = [];
        for (const message of messages) {
            // After a tool it is the model's turn. The user was first when a command was refused.
            if (message.role === "user" && all[all.length - 1]?.role === "tool") all.push({ "role": "assistant", "content": "All right." });
            if (message.tool_calls) message.tool_calls.forEach(call => call.id = shortId(call.id));
            if (message.tool_call_id) message.tool_call_id = shortId(message.tool_call_id);
            all.push(message);
        }
        return all;
    }
}
