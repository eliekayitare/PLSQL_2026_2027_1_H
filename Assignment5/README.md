# Assignment 5 - Registrar Module

#attachment:Pasted text #1

## Phase 0: Setup and SQL Baseline

Completed the setup and baseline script:

- Checks whether `REGISTRAR_LOG_SEQ` already exists before creating it.
- Checks whether `REGISTRAR_LOG` already exists before creating it.
- Preserves the existing database objects when they are already present.
- Creates a tuition baseline for students 1001 through 1010.
- Creates a Computer Science grade-distribution baseline.
- Lists existing standalone functions and procedures that will later be replaced.

The live schema uses:

- `Active` for active student and enrollment statuses.
- `COURSES.DEPARTMENT` for the department name.
- `150000` RWF as the tuition rate per credit.

The Phase 0 script was validated against the `auca_database` Oracle connection.
The baseline queries executed successfully and produced the expected rows.

#attachment:Pasted text #2

## Phase 1: `reg_constants_pkg`

This package specification stores the fixed values used by the Registrar
Module in one place: grade boundaries, score limits, rounding step, GPA
formula values, advanced-course GPA requirement, tuition rate, active status,
and log action names. It intentionally has no package body.

### README Question 1 Answer:

- **Why this package has no body:** A package body is only required if the package contains private/public executable routines, cursors, or type definitions that need implementation code. `reg_constants_pkg` contains purely static compile-time constants (`CONSTANT NUMBER/VARCHAR2`), so no procedural body is necessary.
- **What needs to be recompiled if the tuition rate changes:** Only `reg_constants_pkg` and `report_pkg` (which directly references `c_tuition_per_credit` through `tuition_for_credits`) would need to be recompiled. Because PL/SQL constants are inlined during compilation depending on how they are referenced, any dependent packages utilizing the constant directly should be recompiled to pick up the updated value.
