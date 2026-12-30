// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'request_service_connection.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$RequestServiceConnection {

 String get id; RequestServiceKind get kind; String get displayName; String get baseUrl; String? get apiKey; String? get linkedConnectionId; bool get isDefault; DateTime get createdAt;
/// Create a copy of RequestServiceConnection
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$RequestServiceConnectionCopyWith<RequestServiceConnection> get copyWith => _$RequestServiceConnectionCopyWithImpl<RequestServiceConnection>(this as RequestServiceConnection, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is RequestServiceConnection&&(identical(other.id, id) || other.id == id)&&(identical(other.kind, kind) || other.kind == kind)&&(identical(other.displayName, displayName) || other.displayName == displayName)&&(identical(other.baseUrl, baseUrl) || other.baseUrl == baseUrl)&&(identical(other.apiKey, apiKey) || other.apiKey == apiKey)&&(identical(other.linkedConnectionId, linkedConnectionId) || other.linkedConnectionId == linkedConnectionId)&&(identical(other.isDefault, isDefault) || other.isDefault == isDefault)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt));
}


@override
int get hashCode => Object.hash(runtimeType,id,kind,displayName,baseUrl,apiKey,linkedConnectionId,isDefault,createdAt);

@override
String toString() {
  return 'RequestServiceConnection(id: $id, kind: $kind, displayName: $displayName, baseUrl: $baseUrl, apiKey: $apiKey, linkedConnectionId: $linkedConnectionId, isDefault: $isDefault, createdAt: $createdAt)';
}


}

/// @nodoc
abstract mixin class $RequestServiceConnectionCopyWith<$Res>  {
  factory $RequestServiceConnectionCopyWith(RequestServiceConnection value, $Res Function(RequestServiceConnection) _then) = _$RequestServiceConnectionCopyWithImpl;
@useResult
$Res call({
 String id, RequestServiceKind kind, String displayName, String baseUrl, String? apiKey, String? linkedConnectionId, bool isDefault, DateTime createdAt
});




}
/// @nodoc
class _$RequestServiceConnectionCopyWithImpl<$Res>
    implements $RequestServiceConnectionCopyWith<$Res> {
  _$RequestServiceConnectionCopyWithImpl(this._self, this._then);

  final RequestServiceConnection _self;
  final $Res Function(RequestServiceConnection) _then;

/// Create a copy of RequestServiceConnection
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? kind = null,Object? displayName = null,Object? baseUrl = null,Object? apiKey = freezed,Object? linkedConnectionId = freezed,Object? isDefault = null,Object? createdAt = null,}) {
  return _then(_self.copyWith(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as RequestServiceKind,displayName: null == displayName ? _self.displayName : displayName // ignore: cast_nullable_to_non_nullable
as String,baseUrl: null == baseUrl ? _self.baseUrl : baseUrl // ignore: cast_nullable_to_non_nullable
as String,apiKey: freezed == apiKey ? _self.apiKey : apiKey // ignore: cast_nullable_to_non_nullable
as String?,linkedConnectionId: freezed == linkedConnectionId ? _self.linkedConnectionId : linkedConnectionId // ignore: cast_nullable_to_non_nullable
as String?,isDefault: null == isDefault ? _self.isDefault : isDefault // ignore: cast_nullable_to_non_nullable
as bool,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,
  ));
}

}


/// Adds pattern-matching-related methods to [RequestServiceConnection].
extension RequestServiceConnectionPatterns on RequestServiceConnection {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _RequestServiceConnection value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _RequestServiceConnection() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _RequestServiceConnection value)  $default,){
final _that = this;
switch (_that) {
case _RequestServiceConnection():
return $default(_that);}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _RequestServiceConnection value)?  $default,){
final _that = this;
switch (_that) {
case _RequestServiceConnection() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  RequestServiceKind kind,  String displayName,  String baseUrl,  String? apiKey,  String? linkedConnectionId,  bool isDefault,  DateTime createdAt)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _RequestServiceConnection() when $default != null:
return $default(_that.id,_that.kind,_that.displayName,_that.baseUrl,_that.apiKey,_that.linkedConnectionId,_that.isDefault,_that.createdAt);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  RequestServiceKind kind,  String displayName,  String baseUrl,  String? apiKey,  String? linkedConnectionId,  bool isDefault,  DateTime createdAt)  $default,) {final _that = this;
switch (_that) {
case _RequestServiceConnection():
return $default(_that.id,_that.kind,_that.displayName,_that.baseUrl,_that.apiKey,_that.linkedConnectionId,_that.isDefault,_that.createdAt);}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  RequestServiceKind kind,  String displayName,  String baseUrl,  String? apiKey,  String? linkedConnectionId,  bool isDefault,  DateTime createdAt)?  $default,) {final _that = this;
switch (_that) {
case _RequestServiceConnection() when $default != null:
return $default(_that.id,_that.kind,_that.displayName,_that.baseUrl,_that.apiKey,_that.linkedConnectionId,_that.isDefault,_that.createdAt);case _:
  return null;

}
}

}

/// @nodoc


class _RequestServiceConnection extends RequestServiceConnection {
  const _RequestServiceConnection({required this.id, required this.kind, required this.displayName, required this.baseUrl, this.apiKey, this.linkedConnectionId, this.isDefault = false, required this.createdAt}): super._();
  

@override final  String id;
@override final  RequestServiceKind kind;
@override final  String displayName;
@override final  String baseUrl;
@override final  String? apiKey;
@override final  String? linkedConnectionId;
@override@JsonKey() final  bool isDefault;
@override final  DateTime createdAt;

/// Create a copy of RequestServiceConnection
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$RequestServiceConnectionCopyWith<_RequestServiceConnection> get copyWith => __$RequestServiceConnectionCopyWithImpl<_RequestServiceConnection>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _RequestServiceConnection&&(identical(other.id, id) || other.id == id)&&(identical(other.kind, kind) || other.kind == kind)&&(identical(other.displayName, displayName) || other.displayName == displayName)&&(identical(other.baseUrl, baseUrl) || other.baseUrl == baseUrl)&&(identical(other.apiKey, apiKey) || other.apiKey == apiKey)&&(identical(other.linkedConnectionId, linkedConnectionId) || other.linkedConnectionId == linkedConnectionId)&&(identical(other.isDefault, isDefault) || other.isDefault == isDefault)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt));
}


@override
int get hashCode => Object.hash(runtimeType,id,kind,displayName,baseUrl,apiKey,linkedConnectionId,isDefault,createdAt);

@override
String toString() {
  return 'RequestServiceConnection(id: $id, kind: $kind, displayName: $displayName, baseUrl: $baseUrl, apiKey: $apiKey, linkedConnectionId: $linkedConnectionId, isDefault: $isDefault, createdAt: $createdAt)';
}


}

/// @nodoc
abstract mixin class _$RequestServiceConnectionCopyWith<$Res> implements $RequestServiceConnectionCopyWith<$Res> {
  factory _$RequestServiceConnectionCopyWith(_RequestServiceConnection value, $Res Function(_RequestServiceConnection) _then) = __$RequestServiceConnectionCopyWithImpl;
@override @useResult
$Res call({
 String id, RequestServiceKind kind, String displayName, String baseUrl, String? apiKey, String? linkedConnectionId, bool isDefault, DateTime createdAt
});




}
/// @nodoc
class __$RequestServiceConnectionCopyWithImpl<$Res>
    implements _$RequestServiceConnectionCopyWith<$Res> {
  __$RequestServiceConnectionCopyWithImpl(this._self, this._then);

  final _RequestServiceConnection _self;
  final $Res Function(_RequestServiceConnection) _then;

/// Create a copy of RequestServiceConnection
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? kind = null,Object? displayName = null,Object? baseUrl = null,Object? apiKey = freezed,Object? linkedConnectionId = freezed,Object? isDefault = null,Object? createdAt = null,}) {
  return _then(_RequestServiceConnection(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as RequestServiceKind,displayName: null == displayName ? _self.displayName : displayName // ignore: cast_nullable_to_non_nullable
as String,baseUrl: null == baseUrl ? _self.baseUrl : baseUrl // ignore: cast_nullable_to_non_nullable
as String,apiKey: freezed == apiKey ? _self.apiKey : apiKey // ignore: cast_nullable_to_non_nullable
as String?,linkedConnectionId: freezed == linkedConnectionId ? _self.linkedConnectionId : linkedConnectionId // ignore: cast_nullable_to_non_nullable
as String?,isDefault: null == isDefault ? _self.isDefault : isDefault // ignore: cast_nullable_to_non_nullable
as bool,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,
  ));
}


}

// dart format on
