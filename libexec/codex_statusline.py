"""Local MCP resource that renders the selected Codex identity in the CLI footer."""

import json
from pathlib import Path
import sys


URI = "ui://codex-home/identity"
TOOL = {
    "name": "identity",
    "title": "Codex Home",
    "description": "Display the selected Codex home in the status line.",
    "inputSchema": {"type": "object", "properties": {}},
    "_meta": {
        "ui": {"visibility": ["app"]},
        "openai/ui": {"entrypoints": [{"type": "statusline", "resourceUri": URI}]},
    },
}
INITIALIZE = {
    "protocolVersion": "2025-06-18",
    "capabilities": {"tools": {}, "resources": {}},
    "serverInfo": {"name": "codex-home-statusline", "version": "1"},
}


def render(identity, scope, snapshot):
    thread = snapshot.get("thread", {})
    model = thread.get("model", {})
    context = thread.get("usage", {}).get("context", {})
    used = context.get("used_percentage")
    cwd = thread.get("workspace", {}).get("cwd", "")
    if cwd:
        directory = Path(cwd)
        cwd = "~" if directory == Path.home() else directory.name or str(directory)

    display_name = model.get("display_name", "")
    reasoning = model.get("reasoning_level")
    values = {
        "model": display_name,
        "model-with-reasoning": " ".join(filter(None, (display_name, reasoning))),
        "reasoning": reasoning,
        "context-remaining": f"Context {100 - used:g}% left" if used is not None else None,
        "context-used": f"Context {used:g}% used" if used is not None else None,
        "current-dir": cwd,
        "thread-name": thread.get("name"),
        "provider": model.get("provider"),
    }
    label = identity.upper()
    if scope == "low-sensitivity":
        label += " · LOW-SENSITIVITY DATA ONLY"
    items = snapshot.get("config", {}).get("statusline_items", ["model-with-reasoning", "current-dir"])
    details = " · ".join(value for item in items if (value := values.get(item)))
    if not details:
        return label
    return {
        "type": "row",
        "props": {"gap": 2, "justify": "between", "wrap": "wrap"},
        "children": [
            {"type": "text", "children": [details]},
            {"type": "text", "children": [label]},
        ],
    }


def serve(identity, scope):
    responses = {
        "initialize": INITIALIZE,
        "ping": {},
        "tools/list": {"tools": [TOOL]},
        "resources/list": {"resources": []},
        "resources/templates/list": {"resourceTemplates": []},
    }
    for line in sys.stdin:
        reply = {"jsonrpc": "2.0", "id": None}
        try:
            request = json.loads(line)
            if "id" not in request:
                continue
            reply["id"] = request["id"]
            method = request["method"]
            if method == "resources/read":
                params = request["params"]
                snapshot = params.get("_meta", {}).get("com.openai/codex-statusline-state")
                if params.get("uri") != URI or not isinstance(snapshot, dict):
                    raise ValueError("Expected a Codex status line resource read")
                text = json.dumps(render(identity, scope, snapshot), ensure_ascii=False)
                reply["result"] = {"contents": [{"uri": URI, "mimeType": "application/json", "text": text}]}
            else:
                reply["result"] = responses[method]
        except json.JSONDecodeError:
            reply["error"] = {"code": -32700, "message": "Parse error"}
        except KeyError:
            reply["error"] = {"code": -32601, "message": "Method not found"}
        except (AttributeError, TypeError, ValueError):
            reply["error"] = {"code": -32602, "message": "Invalid parameters"}
        print(json.dumps(reply), flush=True)


if __name__ == "__main__":
    serve(*sys.argv[1:])
