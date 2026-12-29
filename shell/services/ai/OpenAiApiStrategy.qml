import QtQuick

ApiStrategy {
    property bool isReasoning: false
    property var toolCall: null // comes in pieces
    
    function buildEndpoint(model: AiModel): string {
        // console.log("[AI] Endpoint: " + model.endpoint);
        return model.endpoint;
    }

    /** For an API that is stricter about the messages. */
    function tidy(messages) { return messages; }

    function buildRequestData(model: AiModel, messages, systemPrompt: string, temperature: real, tools: list<var>, filePath: string) {
        let baseData = {
            "model": model.model,
            "messages": tidy([
                {role: "system", content: systemPrompt},
                ...messages.map((message, i) => {
                    if (message.role === "assistant" && isAnswered(messages, i)) {
                        const call = message.functionCall;
                        return {
                            "role": "assistant",
                            "content": "",
                            "tool_calls": [{ "id": call.id, "type": "function", "function": { "name": call.name, "arguments": JSON.stringify(call.args ?? {}) } }],
                        }
                    }
                    if (i > 0 && message.role !== "assistant" && isAnswered(messages, i - 1)) {
                        return { "role": "tool", "tool_call_id": message.functionCall.id, "content": message.functionResponse }
                    }
                    return {
                        "role": message.role,
                        "content": message.rawContent,
                    }
                }),
            ]),
            "stream": true,
            "temperature": temperature,
        };
        if (tools.length > 0) baseData.tools = tools; // an empty list is an error
        return model.extraParams ? Object.assign({}, baseData, model.extraParams) : baseData;
    }

    function buildAuthorizationHeader(apiKeyEnvVarName: string): string {
        return `-H "Authorization: Bearer \$\{${apiKeyEnvVarName}\}"`;
    }

    function parseResponseLine(line, message) {
        // Remove 'data: ' prefix if present and trim whitespace
        let cleanData = line.trim();
        if (cleanData.startsWith("data:")) {
            cleanData = cleanData.slice(5).trim();
        }

        // console.log("[AI] OpenAI: Data:", cleanData);
        
        // Handle special cases
        if (!cleanData || cleanData.startsWith(":")) return {};
        if (cleanData === "[DONE]") {
            return { finished: true };
        }
        
        // Real stuff
        try {
            const dataJson = JSON.parse(cleanData);

            // Error response handling
            const error = dataJson.error ?? (dataJson.choices || typeof dataJson.message === "object" ? undefined : dataJson.message ?? dataJson.detail); // Mistral's have no name
            if (error) {
                const errorMsg = `**Error**: ${error.message || (typeof error === "string" ? error : JSON.stringify(error))}`;
                message.rawContent += errorMsg;
                message.content += errorMsg;
                return { finished: true };
            }

            // One at a time. A model that wanted several asks again.
            const piece = dataJson.choices?.[0]?.delta?.tool_calls?.find(call => (call.index ?? 0) === 0);
            if (piece) {
                if (!toolCall) toolCall = { "id": "", "name": "", "args": "" };
                if (piece.id) toolCall.id = piece.id;
                if (piece.function?.name) toolCall.name = piece.function.name;
                const args = piece.function?.arguments ?? "";
                toolCall.args += typeof args === "string" ? args : JSON.stringify(args);
            }

            let newContent = "";

            const responseContent = dataJson.choices?.[0]?.delta?.content || dataJson.message?.content;
            const responseReasoning = dataJson.choices?.[0]?.delta?.reasoning || dataJson.choices?.[0]?.delta?.reasoning_content;

            if (responseContent && responseContent.length > 0) {
                if (isReasoning) {
                    isReasoning = false;
                    const endBlock = "\n\n</think>\n\n";
                    message.content += endBlock;
                    message.rawContent += endBlock;
                }
                newContent = responseContent;
            } else if (responseReasoning && responseReasoning.length > 0) {
                if (!isReasoning) {
                    isReasoning = true;
                    const startBlock = "\n\n<think>\n\n";
                    message.rawContent += startBlock;
                    message.content += startBlock;
                }
                newContent = responseReasoning;
            }

            message.content += newContent;
            message.rawContent += newContent;

            // Usage metadata
            if (dataJson.usage) {
                return {
                    tokenUsage: {
                        input: dataJson.usage.prompt_tokens ?? -1,
                        output: dataJson.usage.completion_tokens ?? -1,
                        total: dataJson.usage.total_tokens ?? -1
                    }
                };
            }

            if (dataJson.done) {
                return { finished: true };
            }
            
        } catch (e) {
            console.log("[AI] OpenAI: Could not parse line: ", e);
            message.rawContent += line;
            message.content += line;
        }
        
        return {};
    }
    
    function onRequestFinished(message) {
        const call = toolCall;
        toolCall = null;
        if (!call || call.name.length === 0) return {};
        try {
            return { functionCall: { "id": call.id || `call-${Date.now()}`, "name": call.name, "args": JSON.parse(call.args || "{}") } };
        } catch (e) {
            const words = `**Error**: the call of ${call.name} was cut off`;
            message.rawContent += words;
            message.content += words;
            return {};
        }
    }
    
    function reset() {
        isReasoning = false;
        toolCall = null;
    }

}
