"""Ask CourtEdge - web version (Streamlit).

Run from the project folder, with the venv active:
    streamlit run app/web_app.py
It opens http://localhost:8501 in your browser. Stop it with Ctrl+C in the terminal.
"""
import sys
from pathlib import Path

import streamlit as st

sys.path.insert(0, str(Path(__file__).resolve().parent))
from courtedge_ai import AskCourtEdge  # noqa: E402

st.set_page_config(page_title="Ask CourtEdge", page_icon="🏐", layout="wide")


@st.cache_resource
def get_ai():
    return AskCourtEdge()


ai = get_ai()

st.title("🏐 Ask CourtEdge")
st.caption(f"Questions in plain English, answered from the CourtEdge Oracle database. "
           f"Connected as AI_READER · model {ai.model}")

with st.sidebar:
    st.header("What the AI can see")
    st.code(ai.schema, language=None)
    st.header("Safety")
    st.write("1. Only one SELECT on the views above is allowed.\n"
             "2. Oracle itself lets AI_READER read only these views.")
    test = st.text_input("Try SQL against the safety check", "DELETE FROM players")
    c1, c2 = st.columns(2)
    if c1.button("Safety check"):
        try:
            ai.check_sql(test)
            st.success("Allowed by the safety check")
        except ValueError as e:
            st.error(f"Refused by the safety check: {e}")
    if c2.button("Send to Oracle"):
        msg = ai.try_direct(test)
        (st.error if msg.startswith("REFUSED") else st.warning)(msg)

if "history" not in st.session_state:
    st.session_state.history = []


def render(r):
    with st.chat_message("user"):
        st.write(r["question"])
    with st.chat_message("assistant"):
        st.write(r["answer"])
        if r["note"]:
            st.caption(r["note"])
        if r["sql"]:
            with st.expander("SQL the AI wrote", expanded=True):
                st.code(r["sql"], language="sql")
        if r["rows"] is not None:
            with st.expander("Rows returned by Oracle", expanded=True):
                st.dataframe(r["rows"], hide_index=True)


for r in st.session_state.history:
    render(r)

question = st.chat_input("e.g. Who were the top 5 women by attack efficiency in 2017/18?")
if question:
    with st.spinner("Asking CourtEdge ..."):
        try:
            result = ai.ask(question)
        except Exception as e:  # network / service problems
            result = {"question": question, "sql": None, "rows": None,
                      "answer": "The AI service is not reachable right now.", "note": str(e)}
    st.session_state.history.append(result)
    render(result)
