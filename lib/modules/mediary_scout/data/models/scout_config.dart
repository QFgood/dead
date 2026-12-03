import 'package:flutter/foundation.dart';

import '../../../../core/network/network_exceptions.dart';

enum DriveBrand {
  pan115('115', '115 网盘'),
  quark('quark', '夸克网盘'),
  pan123('pan123', '123 网盘'),
  tianyi('tianyi', '天翼云盘');

  const DriveBrand(this.path, this.label);
  final String path, label;
}

@immutable
class ScoutStorage {
  const ScoutStorage({required this.id, required this.brand, this.name = ''});
  final String id, brand, name;
  String get label => name.isNotEmpty
      ? name
      : DriveBrand.values
              .where((value) => value.path == brand)
              .firstOrNull
              ?.label ??
          brand;

  factory ScoutStorage.fromJson(Json json) => ScoutStorage(
      id: jsonString(json['id']),
      brand: jsonString(json['brand']),
      name: jsonString(json['name']));
  Json toJson() => {'id': id, 'brand': brand, 'name': name};
  ScoutStorage copyWith({String? id, String? brand, String? name}) =>
      ScoutStorage(
          id: id ?? this.id,
          brand: brand ?? this.brand,
          name: name ?? this.name);
}

@immutable
class ScoutConfig {
  ScoutConfig(
      {this.quality = '',
      this.language = '',
      this.sweepTime = '',
      this.pansouBaseUrl = '',
      this.tmdbApiKey = '',
      this.ntfyUrl = '',
      Map<String, String> llm = const {},
      Map<String, String> prowlarr = const {},
      Map<String, String> push = const {},
      Iterable<ScoutStorage> storages = const []})
      : llm = Map.unmodifiable(llm),
        prowlarr = Map.unmodifiable(prowlarr),
        push = Map.unmodifiable(push),
        storages = List.unmodifiable(storages);
  final String quality, language, sweepTime, pansouBaseUrl, tmdbApiKey, ntfyUrl;
  final Map<String, String> llm, prowlarr, push;
  final List<ScoutStorage> storages;

  factory ScoutConfig.fromJson(Json json) => ScoutConfig(
        quality: jsonString(json['qualityPreference']),
        language: jsonString(json['preferredLanguage']),
        sweepTime: jsonString(json['dailySweepTime']),
        pansouBaseUrl: jsonString(json['pansouBaseUrl']),
        tmdbApiKey: jsonString(json['tmdbApiKey']),
        llm: _strings(json['llm']),
        prowlarr: _strings(json['prowlarr']),
        push: _strings(json['push']),
        ntfyUrl: jsonString(jsonMap(jsonMap(json['push'])['ntfy'])['url']),
        storages: jsonList(json['storages'])
            .whereType<Map>()
            .map((item) => ScoutStorage.fromJson(jsonMap(item)))
            .where((item) => item.id.isNotEmpty),
      );

  static Map<String, String> _strings(Object? value) => {
        for (final entry in jsonMap(value).entries)
          if (entry.value is String) entry.key: entry.value as String,
      };

  Json toJson() => {
        'qualityPreference': quality,
        'preferredLanguage': language,
        'dailySweepTime': sweepTime,
        'pansouBaseUrl': pansouBaseUrl,
        'tmdbApiKey': tmdbApiKey,
        'llm': llm,
        'prowlarr': prowlarr,
        'push': {
          ...push,
          if (ntfyUrl.isNotEmpty) 'ntfy': {'url': ntfyUrl}
        },
        'storages': storages.map((storage) => storage.toJson()).toList()
      };

  ScoutConfig copyWith(
          {String? quality,
          String? language,
          String? sweepTime,
          String? pansouBaseUrl,
          String? tmdbApiKey,
          String? ntfyUrl,
          Map<String, String>? llm,
          Map<String, String>? prowlarr,
          Map<String, String>? push,
          Iterable<ScoutStorage>? storages}) =>
      ScoutConfig(
          quality: quality ?? this.quality,
          language: language ?? this.language,
          sweepTime: sweepTime ?? this.sweepTime,
          pansouBaseUrl: pansouBaseUrl ?? this.pansouBaseUrl,
          tmdbApiKey: tmdbApiKey ?? this.tmdbApiKey,
          ntfyUrl: ntfyUrl ?? this.ntfyUrl,
          llm: llm ?? this.llm,
          prowlarr: prowlarr ?? this.prowlarr,
          push: push ?? this.push,
          storages: storages ?? this.storages);
}
