import 'package:flutter/material.dart';

import 'travel_package_model.dart';

/// Where an announcement's button leads.
enum AnnouncementTarget {
  none,
  offers,

  /// One offer: [Announcement.offerId].
  offer,
  hotels,
  cars,
  attractions,
  visa,
  url,
}

/// A message the admin publishes on the home screen.
class Announcement {
  final String id;
  final String title;
  final String titleAr;
  final String body;
  final String bodyAr;
  final String imageUrl;
  final AnnouncementTarget target;
  final String linkUrl;
  final String offerId;

  /// First and last day it is shown, both included; null means no limit.
  final DateTime? startsOn;
  final DateTime? endsOn;
  final bool isActive;
  final int sortOrder;

  /// live, scheduled, ended or hidden; only the admin list has it.
  final String status;

  const Announcement({
    this.id = '',
    this.title = '',
    this.titleAr = '',
    this.body = '',
    this.bodyAr = '',
    this.imageUrl = '',
    this.target = AnnouncementTarget.none,
    this.linkUrl = '',
    this.offerId = '',
    this.startsOn,
    this.endsOn,
    this.isActive = true,
    this.sortOrder = 0,
    this.status = '',
  });

  /// A draft that opens the offer, with the offer's own words.
  factory Announcement.forOffer(TravelPackage offer) => Announcement(
        title: _cut(offer.title, 120),
        titleAr: _cut(offer.titleAr, 120),
        body: _cut(offer.description, 1000),
        bodyAr: _cut(offer.descriptionAr, 1000),
        imageUrl: offer.imageUrl.startsWith('https://') ? offer.imageUrl : '',
        target: AnnouncementTarget.offer,
        offerId: offer.id,
      );

  /// The server counts characters like Dart does, and has a limit.
  static String _cut(String text, int max) {
    if (text.length <= max) return text;
    var short = text.characters;
    while (short.string.length >= max) {
      short = short.skipLast(1);
    }
    return '${short.string}…';
  }

  factory Announcement.fromJson(Map<String, dynamic> json) {
    String text(String key) => (json[key] ?? '').toString();
    return Announcement(
      id: text('id'),
      title: text('title'),
      titleAr: text('title_ar'),
      body: text('body'),
      bodyAr: text('body_ar'),
      imageUrl: text('image_url'),
      // Announcements saved before 'offer' existed name their offer too.
      target: text('target') == 'offers' && text('offer_id').isNotEmpty
          ? AnnouncementTarget.offer
          : AnnouncementTarget.values.asNameMap()[text('target')] ??
              AnnouncementTarget.none,
      linkUrl: text('link_url'),
      offerId: text('offer_id'),
      startsOn: DateTime.tryParse(text('starts_on')),
      endsOn: DateTime.tryParse(text('ends_on')),
      isActive: json['is_active'] != false,
      sortOrder: (json['sort_order'] as num?)?.toInt() ?? 0,
      status: text('status'),
    );
  }

  Map<String, dynamic> toJson() => {
        'title': title,
        'title_ar': titleAr,
        'body': body,
        'body_ar': bodyAr,
        'image_url': imageUrl,
        'target': target.name,
        'link_url': linkUrl,
        'offer_id': offerId,
        'starts_on': _day(startsOn),
        'ends_on': _day(endsOn),
        'is_active': isActive,
        'sort_order': sortOrder,
      };

  static String? _day(DateTime? value) =>
      value == null ? null : DateUtils.dateOnly(value).toString().split(' ')[0];

  /// The text in the user's language, or in the other one when the admin
  /// wrote only that.
  String displayTitle(String languageCode) =>
      _pick(languageCode, title, titleAr);

  String displayBody(String languageCode) => _pick(languageCode, body, bodyAr);

  static String _pick(String languageCode, String english, String arabic) {
    final (first, second) =
        languageCode == 'ar' ? (arabic, english) : (english, arabic);
    return first.trim().isNotEmpty ? first : second;
  }
}
