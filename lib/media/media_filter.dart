import 'package:json_annotation/json_annotation.dart';

part 'media_filter.g.dart';

@JsonSerializable()
class MediaFilter {
  @JsonKey(defaultValue: '')
  final String filter;
  @JsonKey(defaultValue: 'string')
  final String filterType;
  @JsonKey(defaultValue: '')
  final String key;
  @JsonKey(defaultValue: '')
  final String title;
  @JsonKey(defaultValue: 'filter')
  final String type;

  MediaFilter({
    required this.filter,
    required this.filterType,
    required this.key,
    required this.title,
    required this.type,
  });

  factory MediaFilter.fromJson(Map<String, dynamic> json) => _$MediaFilterFromJson(json);

  Map<String, dynamic> toJson() => _$MediaFilterToJson(this);
}

/// Extracts the real filter value to send back on the wire from a
/// [MediaFilterValue.key]. Plex's key is a URL — either a query string
/// (`?genre=Action`) or a path whose last segment is the value/tag id
/// (`/library/sections/1/genre/12345`); Jellyfin's key is already the bare
/// value. Shared by [filters_bottom_sheet.dart] (the general filter picker)
/// and the Genres library tab so both agree on the same extraction.
String extractFilterValue(String key, String filterName) {
  if (key.contains('?')) {
    final queryStart = key.indexOf('?');
    final queryString = key.substring(queryStart + 1);
    final params = Uri.splitQueryString(queryString);
    return params[filterName] ?? key;
  } else if (key.startsWith('/')) {
    return key.split('/').last;
  }
  return key;
}

@JsonSerializable(includeIfNull: false)
class MediaFilterValue {
  @JsonKey(defaultValue: '')
  final String key;
  @JsonKey(defaultValue: '')
  final String title;
  final String? type;

  MediaFilterValue({required this.key, required this.title, this.type});

  factory MediaFilterValue.fromJson(Map<String, dynamic> json) => _$MediaFilterValueFromJson(json);

  Map<String, dynamic> toJson() => _$MediaFilterValueToJson(this);
}
