import 'package:flutter/material.dart';

import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../view_models/package_checkout_view_model.dart';
import 'package_form_fields.dart';

/// What is typed about a traveler.
class PackageTravelerText {
  PackageTravelerText({String? name})
      : name = TextEditingController(text: name);

  final TextEditingController name;
  final nationality = TextEditingController();
  final passport = TextEditingController();

  void dispose() {
    name.dispose();
    nationality.dispose();
    passport.dispose();
  }
}

/// The fields of one traveler, as they are in the passport.
class PackageTravelerCard extends StatelessWidget {
  const PackageTravelerCard({
    super.key,
    required this.index,
    required this.viewModel,
    required this.text,
  });

  final int index;
  final PackageCheckoutViewModel viewModel;
  final PackageTravelerText text;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final traveler = viewModel.travelers[index];
    final now = DateTime.now();
    Key key(String field) => ValueKey('package-traveler-$index-$field');
    return AppCard(
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.packageTravelerNumber(index + 1),
              style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          PackageTextField(
            key: key('name'),
            controller: text.name,
            label: l10n.visaFullName,
            icon: Icons.person_outline,
          ),
          PackageTextField(
            key: key('nationality'),
            controller: text.nationality,
            label: l10n.visaNationality,
            icon: Icons.flag_outlined,
          ),
          PackageTextField(
            key: key('passport'),
            controller: text.passport,
            label: l10n.visaPassportNumber,
            icon: Icons.badge_outlined,
            isRight: PackageCheckoutViewModel.isPassportNumber,
            problem: l10n.visaPassportInvalid,
          ),
          PackageDateField(
            key: key('dob'),
            label: l10n.visaDateOfBirth,
            value: traveler.birth,
            isChecked: viewModel.hasSubmitted,
            first: DateTime(now.year - 110),
            last: now.subtract(const Duration(days: 1)),
            initial: DateTime(now.year - 30),
            onPicked: (day) => viewModel.setBirth(traveler, day),
          ),
          PackageDateField(
            key: key('expiry'),
            label: l10n.visaPassportExpiry,
            value: traveler.passportExpiry,
            isChecked: viewModel.hasSubmitted,
            first: now,
            last: DateTime(now.year + 15),
            initial: DateTime(now.year + 3),
            onPicked: (day) => viewModel.setExpiry(traveler, day),
          ),
        ],
      ),
    );
  }
}
