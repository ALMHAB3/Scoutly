-- Country of residence for the visa applicant, separate from nationality.
-- Nullable on purpose: applications created before this column existed keep working.
ALTER TABLE IF EXISTS public.visa_applications
    ADD COLUMN IF NOT EXISTS residence VARCHAR(100);

COMMENT ON COLUMN public.visa_applications.residence IS
    'Applicant country of residence (country name as shown in the app), separate from nationality';
