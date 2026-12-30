import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/utils/money_format.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/flight_model.dart';
import '../flight_labels.dart';

/// Shared blue-gradient title bar and step progress indicator. The booking
/// flow has two steps: Details (fare, travelers, seats) and Pay.
class FlightBookingFlowHeader extends StatelessWidget {
  final String title;
  final int activeStep;
  final VoidCallback? onBack;

  const FlightBookingFlowHeader({
    super.key,
    required this.title,
    required this.activeStep,
    this.onBack,
  }) : assert(activeStep >= 0);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final copy = CheckoutLabels(l10n);
    final labels = [copy.details, copy.pay];
    return Column(
      children: [
        Container(
          height: 70,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: const BoxDecoration(
            gradient: AppColors.primaryGradient,
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(20)),
          ),
          child: Row(
            children: [
              if (onBack != null)
                IconButton(
                  tooltip: l10n.goBack,
                  onPressed: onBack,
                  icon: const Icon(Icons.arrow_back_rounded,
                      color: AppColors.white),
                )
              else
                const SizedBox(width: 48),
              Expanded(
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 48),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 13, 16, 8),
          child: Row(
            children: List.generate(labels.length, (index) {
              final complete = index < activeStep;
              final active = index == activeStep;
              return Expanded(
                child: Padding(
                  padding: EdgeInsetsDirectional.only(
                    end: index == labels.length - 1 ? 0 : 8,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        height: 3,
                        decoration: BoxDecoration(
                          color: complete || active
                              ? AppColors.primary
                              : context.uiBorder,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          if (complete)
                            Icon(Icons.check_circle_rounded,
                                size: 12, color: context.uiPrimary)
                          else if (active)
                            Icon(Icons.circle,
                                size: 11, color: context.uiPrimary)
                          else
                            const SizedBox(width: 11),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              labels[index],
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: active || complete
                                    ? context.uiInk
                                    : context.uiMuted,
                                fontSize: 12,
                                fontWeight: active || complete
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
        ),
      ],
    );
  }
}

class CheckoutScaffold extends StatelessWidget {
  final Widget header;
  final Widget child;
  final Widget footer;
  const CheckoutScaffold({
    super.key,
    required this.header,
    required this.child,
    required this.footer,
  });

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: context.uiPageBackground,
        body: SafeArea(
          child: Column(
            children: [
              header,
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: child,
                  ),
                ),
              ),
              footer,
            ],
          ),
        ),
      );
}

class CheckoutFooter extends StatelessWidget {
  final String total;
  final String caption;
  final String buttonLabel;
  final VoidCallback? onPressed;
  final bool loading;
  const CheckoutFooter({
    super.key,
    required this.total,
    required this.caption,
    required this.buttonLabel,
    required this.onPressed,
    this.loading = false,
  });

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: context.uiSurface,
          border: Border(top: BorderSide(color: context.uiBorder)),
        ),
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 688),
            child: Row(
              children: [
                Expanded(
                  flex: 5,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(total,
                          style: TextStyle(
                              fontSize: 19,
                              color: context.uiInk,
                              fontWeight: FontWeight.w800)),
                      Text(caption,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              TextStyle(color: context.uiMuted, fontSize: 12)),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 4,
                  child: AppButton.label(
                    text: buttonLabel,
                    loading: loading,
                    onPressed: onPressed,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

class CheckoutPanel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  const CheckoutPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
  });

  @override
  Widget build(BuildContext context) => AppCard(
        padding: padding,
        radius: 15,
        child: child,
      );
}

class CheckoutIconTile extends StatelessWidget {
  final IconData icon;
  const CheckoutIconTile({super.key, required this.icon});
  @override
  Widget build(BuildContext context) => Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: context.uiTint,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Icon(icon, color: context.uiPrimary, size: 16),
      );
}

class CheckoutDataRow extends StatelessWidget {
  final String label;
  final String value;
  final bool emphasis;
  const CheckoutDataRow({
    super.key,
    required this.label,
    required this.value,
    this.emphasis = false,
  });

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            Expanded(
              child: Text(label,
                  style: TextStyle(
                    color: emphasis ? context.uiInk : context.uiMuted,
                    fontSize: emphasis ? 14 : 11,
                    fontWeight: emphasis ? FontWeight.w800 : FontWeight.w500,
                  )),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(value,
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    color: emphasis ? context.uiPrimary : context.uiInk,
                    fontSize: emphasis ? 17 : 11,
                    fontWeight: FontWeight.w700,
                  )),
            ),
          ],
        ),
      );
}

class CheckoutEmptyPanel extends StatelessWidget {
  final String message;
  const CheckoutEmptyPanel({super.key, required this.message});
  @override
  Widget build(BuildContext context) => CheckoutPanel(
        child: Row(
          children: [
            Icon(Icons.info_outline_rounded, size: 18, color: context.uiMuted),
            const SizedBox(width: 9),
            Expanded(
              child: Text(message,
                  style: TextStyle(color: context.uiMuted, fontSize: 12)),
            ),
          ],
        ),
      );
}

class CheckoutRouteCaption extends StatelessWidget {
  final FlightModel flight;
  const CheckoutRouteCaption({super.key, required this.flight});
  @override
  Widget build(BuildContext context) => Row(
        children: [
          Expanded(
            child: Text(
              '${flight.originCode}  →  ${flight.destinationCode}',
              style: TextStyle(
                color: context.uiMuted,
                fontSize: 10,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Text(
            '${flight.duration} · ${checkoutShortDate(flight.departureTime)}',
            style: TextStyle(
                color: context.uiMuted,
                fontSize: 12,
                fontWeight: FontWeight.w500),
          ),
        ],
      );
}

class CheckoutTwoColumnValues extends StatelessWidget {
  final String firstLabel;
  final String firstValue;
  final String secondLabel;
  final String secondValue;
  const CheckoutTwoColumnValues({
    super.key,
    required this.firstLabel,
    required this.firstValue,
    required this.secondLabel,
    required this.secondValue,
  });
  @override
  Widget build(BuildContext context) => Row(
        children: [
          Expanded(
              child: CheckoutValueLine(label: firstLabel, value: firstValue)),
          const SizedBox(width: 10),
          Expanded(
              child: CheckoutValueLine(label: secondLabel, value: secondValue)),
        ],
      );
}

class CheckoutValueLine extends StatelessWidget {
  final String label;
  final String value;

  /// Of [value]; the one of the language when null.
  final TextDirection? textDirection;
  const CheckoutValueLine(
      {super.key,
      required this.label,
      required this.value,
      this.textDirection});
  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: context.uiMuted, fontSize: 12)),
          const SizedBox(height: 3),
          Text(
            value.isEmpty ? '—' : value,
            textDirection: textDirection,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                color: context.uiInk,
                fontWeight: FontWeight.w600,
                fontSize: 12),
          ),
        ],
      );
}

InputDecoration checkoutInputDecoration(
        BuildContext context, String label, IconData icon) =>
    InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, size: 17),
      filled: true,
      fillColor: context.uiField,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: BorderSide(color: context.uiBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: BorderSide(color: context.uiPrimary),
      ),
    );

String checkoutMoney(
  String currency,
  double value, {
  String locale = 'en',
}) =>
    formatCurrencyAmount(value, currency, locale: locale);

String checkoutClock(DateTime value) =>
    '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';

String checkoutShortDate(DateTime value) =>
    '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}';

String checkoutMaskPassport(String value) {
  if (value.isEmpty) return '';
  final visible = value.length > 4 ? value.substring(value.length - 4) : value;
  return '${'•' * (value.length - visible.length)}$visible';
}
