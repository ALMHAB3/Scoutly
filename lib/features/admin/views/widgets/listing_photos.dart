import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../global_widgets/app_network_image.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../view_models/partner_listing_form_view_model.dart';
import 'listing_labels.dart';

/// The main photo and the gallery of a hotel.
class HotelPhotosField extends StatelessWidget {
  const HotelPhotosField({super.key, required this.form});

  final PartnerListingFormViewModel form;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.partnerHotelMainPhoto,
            style: Theme.of(context).textTheme.labelLarge,
          ),
          const SizedBox(height: 8),
          ListingMainPhoto(form: form, fallbackIcon: Icons.hotel_rounded),
          const SizedBox(height: 8),
          AppButton.icon(
            onPressed: form.isSaving ? null : form.chooseMainPhoto,
            icon: const Icon(Icons.image_outlined),
            label: Text(l10n.partnerChooseMainPhoto),
            variant: AppButtonVariant.secondary,
          ),
          const SizedBox(height: 10),
          Text(
            l10n.partnerHotelGallery,
            style: Theme.of(context).textTheme.labelLarge,
          ),
          if (form.gallery.isNotEmpty || form.newGallery.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var index = 0; index < form.gallery.length; index++)
                  _galleryTile(
                    image: AppNetworkImage(
                      url: form.gallery[index],
                      width: 86,
                      height: 86,
                    ),
                    onRemove:
                        form.isSaving ? null : () => form.removePhoto(index),
                  ),
                for (var index = 0; index < form.newGallery.length; index++)
                  _galleryTile(
                    image: Image.memory(
                      form.newGallery[index].bytes,
                      width: 86,
                      height: 86,
                      fit: BoxFit.cover,
                      cacheWidth: 172,
                    ),
                    onRemove:
                        form.isSaving ? null : () => form.removeNewPhoto(index),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          AppButton.icon(
            onPressed: form.isSaving ? null : form.addPhotos,
            icon: const Icon(Icons.add_photo_alternate_outlined),
            label: Text(l10n.partnerAddHotelPhotos),
            variant: AppButtonVariant.secondary,
          ),
          if (!form.hasPhoto)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                l10n.partnerHotelPhotoRequired,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
    );
  }

  Widget _galleryTile({
    required Widget image,
    required VoidCallback? onRemove,
  }) =>
      ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: 86,
          height: 86,
          child: Stack(
            fit: StackFit.expand,
            children: [
              image,
              PositionedDirectional(
                top: 2,
                end: 2,
                child: Material(
                  color: AppColors.black54,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: onRemove,
                    child: const Padding(
                      padding: EdgeInsets.all(4),
                      child:
                          Icon(Icons.close, size: 16, color: AppColors.white),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
}

/// Chosen on the device; the photo a car has already is kept until then.
class CarPhotoField extends StatelessWidget {
  const CarPhotoField({super.key, required this.form});

  final PartnerListingFormViewModel form;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            carText(l10n, 'photo'),
            style: Theme.of(context).textTheme.labelLarge,
          ),
          const SizedBox(height: 8),
          ListingMainPhoto(
              form: form, fallbackIcon: Icons.directions_car_rounded),
          const SizedBox(height: 8),
          AppButton.icon(
            key: const ValueKey('partner-car-photo'),
            onPressed: form.isSaving ? null : form.chooseMainPhoto,
            icon: const Icon(Icons.image_outlined),
            label: Text(carText(l10n, 'choose_photo')),
            variant: AppButtonVariant.secondary,
          ),
        ],
      ),
    );
  }
}

class ListingMainPhoto extends StatelessWidget {
  const ListingMainPhoto({
    super.key,
    required this.form,
    required this.fallbackIcon,
  });

  final PartnerListingFormViewModel form;
  final IconData fallbackIcon;

  @override
  Widget build(BuildContext context) {
    final newPhoto = form.newPhoto;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        height: 150,
        child: newPhoto != null
            ? Image.memory(
                newPhoto.bytes,
                fit: BoxFit.cover,
                width: double.infinity,
                cacheWidth: 800,
              )
            : AppNetworkImage(
                url: form.oldPhoto.isEmpty ? null : form.oldPhoto,
                width: double.infinity,
                height: 150,
                fallbackIcon: fallbackIcon,
              ),
      ),
    );
  }
}
