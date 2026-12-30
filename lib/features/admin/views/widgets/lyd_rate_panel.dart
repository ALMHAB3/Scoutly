import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../global_widgets/app_snackbar.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../view_models/lyd_rate_view_model.dart';

/// Admin control for the USD -> LYD reference rate used to show prices in
/// Libyan dinars across the app (the rate provider has no LYD).
class LydRatePanel extends StatefulWidget {
  const LydRatePanel({super.key, this.create = LydRateViewModel.new});

  final LydRateViewModel Function() create;

  @override
  State<LydRatePanel> createState() => _LydRatePanelState();
}

class _LydRatePanelState extends State<LydRatePanel> {
  late final _rate = widget.create();
  late final _controller = TextEditingController(text: _rate.text);
  final _formKey = GlobalKey<FormState>();

  bool get _ar => Localizations.localeOf(context).languageCode == 'ar';

  @override
  void initState() {
    super.initState();
    _rate.refresh().then((_) {
      if (mounted && !_rate.isSaving) _controller.text = _rate.text;
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _rate.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    // Shows what is wrong beside the field; the view model decides.
    _formKey.currentState!.validate();
    final result = await _rate.save(_controller.text);
    if (result == null || !mounted) return;
    if (result.data == null) {
      AppSnackbar.error(
        context,
        result.errorMessage ??
            (_ar ? 'تعذّر حفظ سعر الصرف' : 'Could not save the exchange rate'),
      );
      return;
    }
    _controller.text = _rate.text;
    AppSnackbar.success(
      context,
      _ar ? 'تم تحديث سعر الدينار' : 'Dinar exchange rate updated',
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _rate,
        builder: (context, _) => _panel(context),
      );

  Widget _panel(BuildContext context) {
    return AppCard(
      key: const ValueKey('admin-lyd-rate'),
      padding: const EdgeInsets.all(20),
      radius: 18,
      shadow: false,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _ar ? 'سعر صرف الدينار الليبي' : 'Libyan dinar exchange rate',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              _ar
                  ? 'يُستخدم لعرض الأسعار بالدينار في كل التطبيق. لا يغيّر أسعار المزوّدين الأصلية.'
                  : 'Used to show prices in dinars across the app. Provider prices are not changed.',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 14),
                  child: Text('1 USD =',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: _controller,
                    enabled: !_rate.isSaving,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                    ],
                    validator: (value) => _rate.isValid(value ?? '')
                        ? null
                        : _ar
                            ? 'أدخل سعرًا بين 0.1 و 1000'
                            : 'Enter a rate between 0.1 and 1000',
                    decoration: InputDecoration(
                      suffixText: 'LYD',
                      labelText: _ar ? 'السعر' : 'Rate',
                      errorMaxLines: 2,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: AppButton(
                    onPressed: _rate.isSaving ? null : _save,
                    child: _rate.isSaving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: ScoutlyLoadingIndicator(),
                          )
                        : Text(_ar ? 'حفظ' : 'Save'),
                    expand: false,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
