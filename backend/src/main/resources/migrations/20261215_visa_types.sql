-- Visa type replaces purpose of visit; optional referral reference; stays up to a year.
ALTER TABLE IF EXISTS public.visa_applications ADD COLUMN IF NOT EXISTS visa_type VARCHAR(32);
ALTER TABLE IF EXISTS public.visa_applications ADD COLUMN IF NOT EXISTS referral_reference VARCHAR(100);

-- purpose is legacy: new applications send visa_type instead, old rows keep their value.
ALTER TABLE IF EXISTS public.visa_applications ALTER COLUMN purpose DROP NOT NULL;

-- Stays of six months and one year are visa classes now, so the old 90 day ceiling no longer holds.
ALTER TABLE IF EXISTS public.visa_applications DROP CONSTRAINT IF EXISTS visa_applications_stay_days_check;
ALTER TABLE IF EXISTS public.visa_applications ADD CONSTRAINT visa_applications_stay_days_check CHECK (stay_days BETWEEN 1 AND 365);

ALTER TABLE IF EXISTS public.visa_applications DROP CONSTRAINT IF EXISTS visa_applications_visa_type_check;
ALTER TABLE IF EXISTS public.visa_applications ADD CONSTRAINT visa_applications_visa_type_check CHECK (visa_type IS NULL OR visa_type IN ('visit_single', 'family_reunification', 'work', 'business_single_1m', 'single_3m', 'multiple_6m', 'multiple_12m'));

COMMENT ON COLUMN public.visa_applications.visa_type IS 'Visa class chosen by the applicant; see VISA_TYPES in VisaController';
COMMENT ON COLUMN public.visa_applications.referral_reference IS 'Optional referral or approval reference from the Passport and Immigration Office';
