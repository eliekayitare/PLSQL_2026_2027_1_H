"""Ask CourtEdge - terminal version.

Run from the project folder, with the venv active:
    python app/ask_cli.py

Type a question and press Enter. Commands:
    :views          show what the AI is allowed to see
    :test <sql>     run your own SQL through the safety check (nothing is executed)
    :oracle <sql>   send SQL straight to Oracle as AI_READER, to show Oracle refuses it
    :quit           leave
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from courtedge_ai import AskCourtEdge  # noqa: E402

LINE = "-" * 78


def show(result):
    if result["sql"]:
        print(f"SQL     : {result['sql']}")
    if result["note"]:
        print(f"NOTE    : {result['note']}")
    if result["rows"] is not None:
        print("ROWS    :")
        print(result["rows"].to_string(index=False, max_rows=20))
    print(f"ANSWER  : {result['answer']}")
    print(LINE)


def main():
    print("Starting Ask CourtEdge ...")
    ai = AskCourtEdge()
    print(f"Connected to Oracle as AI_READER | model: {ai.model}")
    print("Ask a question about the volleyball data (:views, :test, :oracle, :quit)")
    print(LINE)
    try:
        while True:
            try:
                q = input("\nYou > ").strip()
            except (EOFError, KeyboardInterrupt):
                break
            if not q:
                continue
            if q in (":quit", ":q", "exit", "quit"):
                break
            if q == ":views":
                print(ai.schema)
                continue
            if q.startswith(":test "):
                try:
                    ai.check_sql(q[6:])
                    print("ALLOWED by the safety check")
                except ValueError as e:
                    print("REFUSED by the safety check:", e)
                continue
            if q.startswith(":oracle "):
                print(ai.try_direct(q[8:]))
                continue
            try:
                show(ai.ask(q))
            except Exception as e:  # network / service problems: keep the app running
                print("ERROR   :", e)
    finally:
        ai.close()
        print("Bye.")


if __name__ == "__main__":
    main()
