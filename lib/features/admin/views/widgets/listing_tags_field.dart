import 'package:flutter/material.dart';

import '../../../../l10n/app_localizations.dart';
import '../../view_models/partner_listing_form_view_model.dart';
import 'listing_decoration.dart';

/// The amenities of a hotel or the features of a car, written one by one.
class ListingTagsField extends StatefulWidget {
  const ListingTagsField({super.key, required this.form, required this.title});

  final PartnerListingFormViewModel form;
  final String title;

  @override
  State<ListingTagsField> createState() => _ListingTagsFieldState();
}

class _ListingTagsFieldState extends State<ListingTagsField> {
  final _input = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ListingTagsField(:form, :title) = widget;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.labelLarge,
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _input,
            focusNode: _focus,
            textInputAction: TextInputAction.done,
            decoration: listingInputDecoration(
              context,
              form.type,
              hintText: l10n.partnerAmenityInputHint,
              suffixIcon: IconButton(
                tooltip: l10n.partnerAmenityAdd,
                onPressed: () {
                  form.addTags(_input.text);
                  _input.clear();
                  _focus.requestFocus();
                },
                icon: const Icon(Icons.add),
              ),
            ),
            onChanged: (value) {
              final comma = value.lastIndexOf(',');
              if (comma < 0) return;
              final pending = value.substring(comma + 1);
              form.addTags(value.substring(0, comma));
              _input.value = TextEditingValue(
                text: pending,
                selection: TextSelection.collapsed(offset: pending.length),
              );
            },
            onFieldSubmitted: (value) {
              form.addTags(value);
              _input.clear();
            },
          ),
          if (form.tags.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final tag in form.tags)
                  InputChip(
                    label: Text(tag),
                    onDeleted: form.isSaving ? null : () => form.removeTag(tag),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
