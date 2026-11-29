PREVIEW

Writes the SQL that a run would execute into a file, without changing anything
in the database. Reading the current state (for example which scripts are already
deployed) still happens, because the plan needs it.

HOW TO USE
  {{tool_name}} deploy --preview
  {{tool_name}} deploy --preview --preview-file ./my_run.sql

WHERE THE FILE GOES
  Default:   <project_home>/logs/preview/<run-id>.sql
  Override:  --preview-file <path>   or env {{APP}}_PREVIEW_FILE   or config key preview_file

WHAT IS IN THE FILE
  Plain SQL statements ending in ';', each preceded by a comment with its position
  and source script. You can open it in DBeaver and run it by hand.

NOTES
  - A statement that looks valid here can still fail on a real run; preview cannot know.
  - Exit code is 0 for a finished preview. See: {{tool_name}} help exit-codes

SEE ALSO
  {{tool_name}} help config      {{tool_name}} help audit
