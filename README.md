 Building MCP servers and connecting them to an AI model

Dec 19, 2026

## What MCP is

MCP (Model Context Protocol) is an open standard that lets an AI application call tools in another program, an MCP server, through one shared message format. Anthropic published it in November 2024, and many AI apps and local-model front-ends now support it.

![One protocol lets any AI app use any tool server](images/01-mcp-at-a-glance.png)

*MCP at a glance · one client, three servers*

The client and the model sit inside the AI app; each server publishes its own tools, and one client can use several servers at once.

An MCP setup has three parts:

- **The model** only produces text. When it wants something done, it writes a structured tool call such as `compile(sources=["main.c"], output="main")`. It never touches files or runs programs itself.
- **The MCP client** is the app around the model: a chat UI, Claude, or an agent script. It connects to servers, shows their tool list to the model, carries out the calls and hands the results back.
- **The MCP server** is a small program that publishes tools (functions with a name, a description and parameters) and runs them when called.
