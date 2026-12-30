// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'trakt_recommendation.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

TraktRecommendation _$TraktRecommendationFromJson(Map<String, dynamic> json) => TraktRecommendation(
  title: json['title'] as String,
  year: (json['year'] as num?)?.toInt(),
  ids: TraktIds.fromJson(json['ids'] as Map<String, dynamic>),
);

Map<String, dynamic> _$TraktRecommendationToJson(TraktRecommendation instance) => <String, dynamic>{
  'title': instance.title,
  'year': instance.year,
  'ids': instance.ids.toJson(),
};
