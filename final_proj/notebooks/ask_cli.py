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

    print(f"Connecting... (model: {db.LLM_LABEL})")
    assistant = Assistant()

    if "--views" in sys.argv:
        print(assistant.catalog)
        assistant.close()
        return

    if assistant.empty_views:
        print("Note: these views have no rows yet, so questions about them get no answer:")
        print("  " + ", ".join(v.lower() for v in assistant.empty_views))

    if args:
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
