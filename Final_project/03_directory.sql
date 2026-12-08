/* Task 3: Give Oracle access to my CSV folder.
   I create a directory object, which is just a name that points to
   the folder on this computer, and then let my retail user read from
   it and write the log files there. */

CREATE OR REPLACE DIRECTORY retail_dir AS 'C:\retail_data';
GRANT READ, WRITE ON DIRECTORY retail_dir TO retail;