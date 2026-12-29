import QtQuick

QtObject {
    /** What `Ai` offers, in the words of this API. */
    function buildTools(tools: list<var>): list<var> {
        return tools.map(tool => ({ "type": "function", "function": { "name": tool.name, "description": tool.description, "parameters": tool.inputSchema } }));
    }
    /** Whether the answer to this message's tool call comes right after it. */
    function isAnswered(messages, index: int): bool {
        const id = messages[index].functionCall?.id;
        return id !== undefined && messages[index + 1]?.role !== "assistant" && messages[index + 1]?.functionCall?.id === id;
    }
    function buildEndpoint(model: AiModel): string { throw new Error("Not implemented") }
    function buildRequestData(model: AiModel, messages, systemPrompt: string, temperature: real, tools: list<var>, filePath: string) { throw new Error("Not implemented") }
    function buildAuthorizationHeader(apiKeyEnvVarName: string): string { throw new Error("Not implemented") }
    function parseResponseLine(line: string, message: AiMessageData) { throw new Error("Not implemented") }
    function onRequestFinished(message: AiMessageData): var { return {} } // Default: no special handling
    function reset() { } // Reset any internal state if needed
    function buildScriptFileSetup(filePath) { return "" } // Default: no setup
    function finalizeScriptContent(scriptContent: string): string { return scriptContent } // Optionally modify/finalize script
}
