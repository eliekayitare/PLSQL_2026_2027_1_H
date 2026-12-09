/* Task 26: 26_ai_reader_user.sql
   I create a separate user for the AI feature. It can log in, and
   nothing else yet. It has no tables of its own and no permission to
   read my tables, so it can only see what I grant it in the next
   task. */

CREATE USER ai_reader IDENTIFIED BY "CHANGE_ME_123";
GRANT CREATE SESSION TO ai_reader;
