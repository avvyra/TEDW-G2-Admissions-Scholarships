# Source data dictionary: Admissions and scholarships

Everything in schema `src` is text, exactly as the extract arrived. An empty value arrives as `NULL`.
The office's rules below say what **valid** data looks like. Not every row follows them. Finding the rows that do not is part of your first load.

For each problem you find, decide: can a rule fix it safely (**fix**), or not (**reject**)? A row that cannot be fixed by a rule goes to your reject table with a reason. Do not guess a value.

## src.applicants: one row per applicant

| Column | Meaning | Office's rule |
|---|---|---|
| `applicant_id` | the admissions id | after cleaning, one row per id |
| `intake_year` | `2025` or `2026` | the 2026 intake is still in progress |
| `full_name` |  |  |
| `feeder_school` | senior high school | there are 12 schools, however many ways the name is typed |
| `applied_program` | program applied for | must be a program in `shared.dim_program`. Letter case does not matter |
| `applied_on, exam_on, result_on, confirmed_on, enrolled_on` | the milestone dates | exported in more than one format. Empty means it has not happened yet. A result cannot come before the exam |
| `exam_score` | entrance exam score | a whole number from 1 to 100 |
| `result` | `ACCEPTED`, `WAITLISTED` or `REJECTED` | empty until released |
| `student_id` | the student id given at enrollment | joins to `shared.dim_student` |
| `updated_at` | last time admissions wrote this row | always `YYYY-MM-DD HH:MM:SS`. Safe to use as a watermark |

## src.scholarships: one row per scholar per term

| Column | Meaning | Office's rule |
|---|---|---|
| `scholarship_id, student_id, academic_term` | who and when | student id and term need the usual cleaning |
| `grant_type` | `ACADEMIC`, `ATHLETIC` or `FINANCIAL` |  |
| `grant_percent` | percent of tuition covered |  |
| `status` | `ACTIVE` or `LOST` | a scholar who did not keep the required GWA has `LOST` in 2025-2 |

## More rules

- Admissions sometimes sends the same row more than once. If the copies are exactly equal, keep one.
- A row with an unknown program, a score outside 1 to 100, or a result dated before the exam cannot be fixed by a rule. Reject it with a reason.
- School names can be fixed by rules (letter case, spaces, `HS` for High School, `Acad.` for Academy).
- **Freshness:** the newest `updated_at` must be within 7 days of the load date. Load date: **2026-06-07**.

## Keys from the shared dimensions

- `student_key`: find the row of `shared.dim_student` for the student id **and** the day: `valid_from` ≤ day < `valid_to`. A student who shifted program has two rows.
- `date_key` is the date as a number (`20260317`). `term_key` is the term as a number (`20251`). `-1` means none.
- `course_key` and `section_key` come from `shared.dim_course` and `shared.dim_section`. `-1` means none.
