/// Visa classes from the Libyan consulate fee schedule.
/// These codes are the values stored in the backend `visa_type` column.
const List<String> visaTypeCodes = <String>[
  'visit_single',
  'family_reunification',
  'work',
  'business_single_1m',
  'single_3m',
  'multiple_6m',
  'multiple_12m',
];

/// Visa type preselected on a new application.
const String defaultVisaType = 'visit_single';
