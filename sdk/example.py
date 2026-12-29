"""Minimal Agent SDK example in Python.

Requires ANTHROPIC_API_KEY in the environment. Run with:
    python example.py "your prompt here"
"""

import asyncio
import sys

from claude_agent_sdk import (
    AssistantMessage,
    ClaudeAgentOptions,
    ResultMessage,
    TextBlock,
    query,
)


async def main() -> None:
    prompt = " ".join(sys.argv[1:]) or (
        "Summarize the top-level files in this repository in one sentence each."
    )

    options = ClaudeAgentOptions(
        cwd=".",
        permission_mode="acceptEdits",
        model="sonnet",
        max_turns=20,
    )

    async for message in query(prompt=prompt, options=options):
        # Stream assistant text as it arrives.
        if isinstance(message, AssistantMessage):
            for block in message.content:
                if isinstance(block, TextBlock):
                    print(block.text, end="", flush=True)
        elif isinstance(message, ResultMessage):
            print(
                f"\n\n— done. turns={message.num_turns} "
                f"cost=${message.total_cost_usd or 0:.4f}"
            )


if __name__ == "__main__":
    asyncio.run(main())
