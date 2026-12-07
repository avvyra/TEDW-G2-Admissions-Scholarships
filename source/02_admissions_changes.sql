-- CSELEC1C Course Project (TEDW). Practice data made for this course, not real records.
\set ON_ERROR_STOP on
SET client_min_messages = warning;
-- Change batch for Admissions. Run once, AFTER your first full load. Note your watermark first.
-- Applicants of the 2026 intake moved forward (exam, result, confirmation), and 20 new applicants.

BEGIN;
DO $$ BEGIN IF EXISTS (SELECT 1 FROM src.applicants WHERE updated_at >= '2026-06-08') THEN
  RAISE EXCEPTION 'This file was already applied. Run the 01 source file again to start over.'; END IF; END $$;

COPY src.applicants (applicant_id, intake_year, full_name, feeder_school, applied_program, applied_on, exam_on, exam_score, result, result_on, confirmed_on, enrolled_on, student_id, updated_at) FROM stdin WITH (FORMAT text, DELIMITER ',');
AP20260271,2026,Jasmine Villanueva, Mabini Science High School,BSIT,2026-06-11,,,,,,,,2026-06-12 09:00:00
AP20260272,2026,Juan Flores,Bagong Silang National High School,BSBIO,2026-06-08,,,,,,,,2026-06-12 09:05:00
AP20260273,2026,Trisha Pascual,Liwanag Integrated School,BSA,2026-06-12,,,,,,,,2026-06-12 09:10:00
AP20260274,2026,Carlo Pascual,Kalayaan Technical High School,BSA,2026-06-12,,,,,,,,2026-06-12 09:15:00
AP20260275,2026,Samantha Reyes,San Roque Academy,BSBA,2026-06-09,,,,,,,,2026-06-12 09:20:00
AP20260276,2026,Vincent Santos,Liwanag Integrated School,BSIS,2026-06-12,,,,,,,,2026-06-12 09:25:00
AP20260277,2026,Ana Robles,Rizal Heights Senior High,ABCOMM,2026-06-12,,,,,,,,2026-06-12 09:30:00
AP20260278,2026,Carla Ocampo,San Roque Academy,BSBIO,2026-06-12,,,,,,,,2026-06-12 09:35:00
AP20260279,2026,Trisha Yap,Bagong Silang National High School,ABELS,2026-06-09,,,,,,,,2026-06-12 09:40:00
AP20260280,2026,Althea Castillo,AMIHAN MONTESSORI SCHOOL,BSCE,2026-06-11,,,,,,,,2026-06-12 09:45:00
AP20260281,2026,Jerome Soriano,Kalayaan Technical High School,BSMATH,2026-06-08,,,,,,,,2026-06-12 09:50:00
AP20260282,2026,Samantha Cruz,Bagong Silang National High School,ABCOMM,2026-06-12,,,,,,,,2026-06-12 09:55:00
AP20260283,2026,Ana Tan,San Roque Academy,ABELS,2026-06-10,,,,,,,,2026-06-12 10:00:00
AP20260284,2026,Miguel Aguilar,Tala Learning Center,BSBA,2026-06-09,,,,,,,,2026-06-12 10:05:00
AP20260285,2026,Luis Flores,Makiling Preparatory School,BSBIO,2026-06-08,,,,,,,,2026-06-12 10:10:00
AP20260286,2026,Jose Domingo,Rizal Heights Senior High,BSA,2026-06-12,,,,,,,,2026-06-12 10:15:00
AP20260287,2026,Jerome Yap,Rizal Heights Senior High,BSMATH,2026-06-09,,,,,,,,2026-06-12 10:20:00
AP20260288,2026,Luis Soriano,Mabini Science High School,ABELS,2026-06-10,,,,,,,,2026-06-12 10:25:00
AP20260289,2026,Maria Villanueva,Rizal Heights Senior High,BSIT,2026-06-10,,,,,,,,2026-06-12 10:30:00
AP20260290,2026,Gabriel Mendoza,Kalayaan Technical High School,bscs,2026-06-10,,,,,,,,2026-06-12 10:35:00
\.

UPDATE src.applicants SET result = 'REJECTED', result_on = '2026-06-08', updated_at = '2026-06-08 09:03:00' WHERE applicant_id = 'AP20260006';
UPDATE src.applicants SET result = 'REJECTED', result_on = '2026-06-07', updated_at = '2026-06-08 09:06:00' WHERE applicant_id = 'AP20260011';
UPDATE src.applicants SET exam_on = '2026-06-12', exam_score = '57', updated_at = '2026-06-08 09:09:00' WHERE applicant_id = 'AP20260018';
UPDATE src.applicants SET exam_on = '2026-06-07', exam_score = '56', updated_at = '2026-06-08 09:12:00' WHERE applicant_id = 'AP20260025';
UPDATE src.applicants SET result = 'WAITLISTED', result_on = '2026-06-10', updated_at = '2026-06-08 09:15:00' WHERE applicant_id = 'AP20260028';
UPDATE src.applicants SET exam_on = '2026-06-07', exam_score = '66', updated_at = '2026-06-08 09:18:00' WHERE applicant_id = 'AP20260033';
UPDATE src.applicants SET result = 'ACCEPTED', result_on = '2026-06-12', updated_at = '2026-06-08 09:21:00' WHERE applicant_id = 'AP20260035';
UPDATE src.applicants SET result = 'WAITLISTED', result_on = '2026-06-07', updated_at = '2026-06-08 09:24:00' WHERE applicant_id = 'AP20260037';
UPDATE src.applicants SET confirmed_on = '2026-06-13', updated_at = '2026-06-08 09:27:00' WHERE applicant_id = 'AP20260041';
UPDATE src.applicants SET exam_on = '2026-06-11', exam_score = '61', updated_at = '2026-06-08 09:30:00' WHERE applicant_id = 'AP20260053';
UPDATE src.applicants SET exam_on = '2026-06-07', exam_score = '62', updated_at = '2026-06-08 09:33:00' WHERE applicant_id = 'AP20260069';
UPDATE src.applicants SET exam_on = '2026-06-07', exam_score = '75', updated_at = '2026-06-08 09:36:00' WHERE applicant_id = 'AP20260071';
UPDATE src.applicants SET exam_on = '2026-06-13', exam_score = '96', updated_at = '2026-06-08 09:39:00' WHERE applicant_id = 'AP20260073';
UPDATE src.applicants SET result = 'ACCEPTED', result_on = '2026-06-11', updated_at = '2026-06-08 09:42:00' WHERE applicant_id = 'AP20260086';
UPDATE src.applicants SET confirmed_on = '2026-06-10', updated_at = '2026-06-08 09:45:00' WHERE applicant_id = 'AP20260099';
UPDATE src.applicants SET result = 'REJECTED', result_on = '2026-06-07', updated_at = '2026-06-08 09:48:00' WHERE applicant_id = 'AP20260102';
UPDATE src.applicants SET result = 'ACCEPTED', result_on = '2026-06-07', updated_at = '2026-06-08 09:51:00' WHERE applicant_id = 'AP20260112';
UPDATE src.applicants SET exam_on = '2026-06-07', exam_score = '81', updated_at = '2026-06-08 09:54:00' WHERE applicant_id = 'AP20260116';
UPDATE src.applicants SET exam_on = '2026-06-13', exam_score = '75', updated_at = '2026-06-08 09:57:00' WHERE applicant_id = 'AP20260119';
UPDATE src.applicants SET confirmed_on = '2026-06-10', updated_at = '2026-06-08 10:00:00' WHERE applicant_id = 'AP20260124';
UPDATE src.applicants SET result = 'WAITLISTED', result_on = '2026-06-09', updated_at = '2026-06-08 10:03:00' WHERE applicant_id = 'AP20260127';
UPDATE src.applicants SET exam_on = '2026-06-12', exam_score = '93', updated_at = '2026-06-08 10:06:00' WHERE applicant_id = 'AP20260130';
UPDATE src.applicants SET result = 'ACCEPTED', result_on = '2026-06-07', updated_at = '2026-06-08 10:09:00' WHERE applicant_id = 'AP20260131';
UPDATE src.applicants SET result = 'WAITLISTED', result_on = '2026-06-07', updated_at = '2026-06-08 10:12:00' WHERE applicant_id = 'AP20260136';
UPDATE src.applicants SET result = 'WAITLISTED', result_on = '2026-06-08', updated_at = '2026-06-08 10:15:00' WHERE applicant_id = 'AP20260139';
UPDATE src.applicants SET exam_on = '2026-06-13', exam_score = '58', updated_at = '2026-06-08 10:18:00' WHERE applicant_id = 'AP20260148';
UPDATE src.applicants SET exam_on = '2026-06-10', exam_score = '43', updated_at = '2026-06-08 10:21:00' WHERE applicant_id = 'AP20260161';
UPDATE src.applicants SET result = 'REJECTED', result_on = '2026-06-08', updated_at = '2026-06-08 10:24:00' WHERE applicant_id = 'AP20260166';
UPDATE src.applicants SET result = 'WAITLISTED', result_on = '2026-06-09', updated_at = '2026-06-08 10:27:00' WHERE applicant_id = 'AP20260170';
UPDATE src.applicants SET exam_on = '2026-06-12', exam_score = '49', updated_at = '2026-06-08 10:30:00' WHERE applicant_id = 'AP20260174';
UPDATE src.applicants SET exam_on = '2026-06-13', exam_score = '79', updated_at = '2026-06-08 10:33:00' WHERE applicant_id = 'AP20260184';
UPDATE src.applicants SET confirmed_on = '2026-06-09', updated_at = '2026-06-08 10:36:00' WHERE applicant_id = 'AP20260185';
UPDATE src.applicants SET exam_on = '2026-06-12', exam_score = '50', updated_at = '2026-06-08 10:39:00' WHERE applicant_id = 'AP20260187';
UPDATE src.applicants SET exam_on = '2026-06-12', exam_score = '59', updated_at = '2026-06-08 10:42:00' WHERE applicant_id = 'AP20260188';
UPDATE src.applicants SET result = 'ACCEPTED', result_on = '2026-06-07', confirmed_on = '2026-06-13', updated_at = '2026-06-08 10:45:00' WHERE applicant_id = 'AP20260193';
UPDATE src.applicants SET confirmed_on = '2026-06-09', updated_at = '2026-06-08 10:48:00' WHERE applicant_id = 'AP20260203';
UPDATE src.applicants SET result = 'ACCEPTED', result_on = '2026-06-09', updated_at = '2026-06-08 10:51:00' WHERE applicant_id = 'AP20260207';
UPDATE src.applicants SET exam_on = '2026-06-10', exam_score = '70', updated_at = '2026-06-08 10:54:00' WHERE applicant_id = 'AP20260208';
UPDATE src.applicants SET confirmed_on = '2026-06-13', updated_at = '2026-06-08 10:57:00' WHERE applicant_id = 'AP20260210';
UPDATE src.applicants SET exam_on = '2026-06-09', exam_score = '45', updated_at = '2026-06-08 11:00:00' WHERE applicant_id = 'AP20260221';
UPDATE src.applicants SET result = 'ACCEPTED', result_on = '2026-06-07', updated_at = '2026-06-08 11:03:00' WHERE applicant_id = 'AP20260224';
UPDATE src.applicants SET exam_on = '2026-06-07', exam_score = '49', updated_at = '2026-06-08 11:06:00' WHERE applicant_id = 'AP20260228';
UPDATE src.applicants SET exam_on = '2026-06-07', exam_score = '52', updated_at = '2026-06-08 11:09:00' WHERE applicant_id = 'AP20260254';
UPDATE src.applicants SET exam_on = '2026-06-09', exam_score = '61', updated_at = '2026-06-08 11:12:00' WHERE applicant_id = 'AP20260257';
UPDATE src.applicants SET exam_on = '2026-06-13', exam_score = '88', updated_at = '2026-06-08 11:15:00' WHERE applicant_id = 'AP20260261';
UPDATE src.applicants SET exam_on = '2026-06-12', exam_score = '54', updated_at = '2026-06-08 11:18:00' WHERE applicant_id = 'AP20260262';
UPDATE src.applicants SET result = 'WAITLISTED', result_on = '2026-06-13', updated_at = '2026-06-08 11:21:00' WHERE applicant_id = 'AP20260267';
COMMIT;
\echo 'Change batch applied.'
