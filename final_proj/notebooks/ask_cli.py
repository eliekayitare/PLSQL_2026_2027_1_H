"""
ask_cli.py - ask the system questions from the terminal.

Run from the notebooks folder, with the venv active and Ollama running:
    python ask_cli.py                             (keeps asking; type exit to stop)
    python ask_cli.py "Which method is better?"   (one question, then stops)
The SQL behind each answer is shown, so you can see what the AI did.
Add --views to print what the AI is told about each view, then stop.
"""

import sys

import db
from ask_core import Assistant


def show(result):
    if result.get("sql"):
        print(f"  [SQL] {result['sql']}")
    print(f"System: {result['answer']}")
    if result.get("table"):
        print("\n".join("    " + line for line in result["table"].splitlines()))
    print()


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]

    print(f"Connecting... (model: {db.OLLAMA_MODEL})")
    assistant = Assistant()

    if "--views" in sys.argv:
        print(assistant.catalog)
        assistant.close()
        return

    if assistant.empty_views:
        print("Note: these views have no rows yet, so questions about them get no answer:")
        print("  " + ", ".join(v.lower() for v in assistant.empty_views))

    if args:                                  # one question from the command line
        show(assistant.ask(" ".join(args)))
        assistant.close()
        return

    print("Ask about I-94 traffic (2012-2018), the 1-7 Oct 2018 forecasts, alerts, roads, permits or the data load.")
    print("Type exit to stop.\n")
    try:
        while True:
            question = input("You: ").strip()
            if question.lower() in ("", "exit", "quit"):
                break
            print("...thinking")
            show(assistant.ask(question))
    except (KeyboardInterrupt, EOFError):
        print()
    finally:
        assistant.close()
        print("Bye.")


if __name__ == "__main__":
    main()
