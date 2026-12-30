// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'profile_request_service_connection.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$ProfileRequestServiceConnection {

 String get profileId; String get requestServiceConnectionId; String get email; String get password; int? get seerrUserId; bool get isDefault; DateTime? get lastUsedAt;
/// Create a copy of ProfileRequestServiceConnection
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ProfileRequestServiceConnectionCopyWith<ProfileRequestServiceConnection> get copyWith => _$ProfileRequestServiceConnectionCopyWithImpl<ProfileRequestServiceConnection>(this as ProfileRequestServiceConnection, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ProfileRequestServiceConnection&&(identical(other.profileId, profileId) || other.profileId == profileId)&&(identical(other.requestServiceConnectionId, requestServiceConnectionId) || other.requestServiceConnectionId == requestServiceConnectionId)&&(identical(other.email, email) || other.email == email)&&(identical(other.password, password) || other.password == password)&&(identical(other.seerrUserId, seerrUserId) || other.seerrUserId == seerrUserId)&&(identical(other.isDefault, isDefault) || other.isDefault == isDefault)&&(identical(other.lastUsedAt, lastUsedAt) || other.lastUsedAt == lastUsedAt));
}


@override
int get hashCode => Object.hash(runtimeType,profileId,requestServiceConnectionId,email,password,seerrUserId,isDefault,lastUsedAt);

@override
String toString() {
  return 'ProfileRequestServiceConnection(profileId: $profileId, requestServiceConnectionId: $requestServiceConnectionId, email: $email, password: $password, seerrUserId: $seerrUserId, isDefault: $isDefault, lastUsedAt: $lastUsedAt)';
}


}

/// @nodoc
abstract mixin class $ProfileRequestServiceConnectionCopyWith<$Res>  {
  factory $ProfileRequestServiceConnectionCopyWith(ProfileRequestServiceConnection value, $Res Function(ProfileRequestServiceConnection) _then) = _$ProfileRequestServiceConnectionCopyWithImpl;
@useResult
$Res call({
 String profileId, String requestServiceConnectionId, String email, String password, int? seerrUserId, bool isDefault, DateTime? lastUsedAt
});




}
/// @nodoc
class _$ProfileRequestServiceConnectionCopyWithImpl<$Res>
    implements $ProfileRequestServiceConnectionCopyWith<$Res> {
  _$ProfileRequestServiceConnectionCopyWithImpl(this._self, this._then);

  final ProfileRequestServiceConnection _self;
  final $Res Function(ProfileRequestServiceConnection) _then;

/// Create a copy of ProfileRequestServiceConnection
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? profileId = null,Object? requestServiceConnectionId = null,Object? email = null,Object? password = null,Object? seerrUserId = freezed,Object? isDefault = null,Object? lastUsedAt = freezed,}) {
  return _then(_self.copyWith(
profileId: null == profileId ? _self.profileId : profileId // ignore: cast_nullable_to_non_nullable
as String,requestServiceConnectionId: null == requestServiceConnectionId ? _self.requestServiceConnectionId : requestServiceConnectionId // ignore: cast_nullable_to_non_nullable
as String,email: null == email ? _self.email : email // ignore: cast_nullable_to_non_nullable
as String,password: null == password ? _self.password : password // ignore: cast_nullable_to_non_nullable
as String,seerrUserId: freezed == seerrUserId ? _self.seerrUserId : seerrUserId // ignore: cast_nullable_to_non_nullable
as int?,isDefault: null == isDefault ? _self.isDefault : isDefault // ignore: cast_nullable_to_non_nullable
as bool,lastUsedAt: freezed == lastUsedAt ? _self.lastUsedAt : lastUsedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,
  ));
}

}


/// Adds pattern-matching-related methods to [ProfileRequestServiceConnection].
extension ProfileRequestServiceConnectionPatterns on ProfileRequestServiceConnection {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ProfileRequestServiceConnection value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ProfileRequestServiceConnection() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ProfileRequestServiceConnection value)  $default,){
final _that = this;
switch (_that) {
case _ProfileRequestServiceConnection():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ProfileRequestServiceConnection value)?  $default,){
final _that = this;
switch (_that) {
case _ProfileRequestServiceConnection() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String profileId,  String requestServiceConnectionId,  String email,  String password,  int? seerrUserId,  bool isDefault,  DateTime? lastUsedAt)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ProfileRequestServiceConnection() when $default != null:
return $default(_that.profileId,_that.requestServiceConnectionId,_that.email,_that.password,_that.seerrUserId,_that.isDefault,_that.lastUsedAt);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String profileId,  String requestServiceConnectionId,  String email,  String password,  int? seerrUserId,  bool isDefault,  DateTime? lastUsedAt)  $default,) {final _that = this;
switch (_that) {
case _ProfileRequestServiceConnection():
return $default(_that.profileId,_that.requestServiceConnectionId,_that.email,_that.password,_that.seerrUserId,_that.isDefault,_that.lastUsedAt);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String profileId,  String requestServiceConnectionId,  String email,  String password,  int? seerrUserId,  bool isDefault,  DateTime? lastUsedAt)?  $default,) {final _that = this;
switch (_that) {
case _ProfileRequestServiceConnection() when $default != null:
return $default(_that.profileId,_that.requestServiceConnectionId,_that.email,_that.password,_that.seerrUserId,_that.isDefault,_that.lastUsedAt);case _:
  return null;

}
}

}

/// @nodoc


class _ProfileRequestServiceConnection extends ProfileRequestServiceConnection {
  const _ProfileRequestServiceConnection({required this.profileId, required this.requestServiceConnectionId, this.email = '', this.password = '', this.seerrUserId, this.isDefault = false, this.lastUsedAt}): super._();
  

@override final  String profileId;
@override final  String requestServiceConnectionId;
@override@JsonKey() final  String email;
@override@JsonKey() final  String password;
@override final  int? seerrUserId;
@override@JsonKey() final  bool isDefault;
@override final  DateTime? lastUsedAt;

/// Create a copy of ProfileRequestServiceConnection
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ProfileRequestServiceConnectionCopyWith<_ProfileRequestServiceConnection> get copyWith => __$ProfileRequestServiceConnectionCopyWithImpl<_ProfileRequestServiceConnection>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _ProfileRequestServiceConnection&&(identical(other.profileId, profileId) || other.profileId == profileId)&&(identical(other.requestServiceConnectionId, requestServiceConnectionId) || other.requestServiceConnectionId == requestServiceConnectionId)&&(identical(other.email, email) || other.email == email)&&(identical(other.password, password) || other.password == password)&&(identical(other.seerrUserId, seerrUserId) || other.seerrUserId == seerrUserId)&&(identical(other.isDefault, isDefault) || other.isDefault == isDefault)&&(identical(other.lastUsedAt, lastUsedAt) || other.lastUsedAt == lastUsedAt));
}


@override
int get hashCode => Object.hash(runtimeType,profileId,requestServiceConnectionId,email,password,seerrUserId,isDefault,lastUsedAt);

@override
String toString() {
  return 'ProfileRequestServiceConnection(profileId: $profileId, requestServiceConnectionId: $requestServiceConnectionId, email: $email, password: $password, seerrUserId: $seerrUserId, isDefault: $isDefault, lastUsedAt: $lastUsedAt)';
}


}

/// @nodoc
abstract mixin class _$ProfileRequestServiceConnectionCopyWith<$Res> implements $ProfileRequestServiceConnectionCopyWith<$Res> {
  factory _$ProfileRequestServiceConnectionCopyWith(_ProfileRequestServiceConnection value, $Res Function(_ProfileRequestServiceConnection) _then) = __$ProfileRequestServiceConnectionCopyWithImpl;
@override @useResult
$Res call({
 String profileId, String requestServiceConnectionId, String email, String password, int? seerrUserId, bool isDefault, DateTime? lastUsedAt
});




}
/// @nodoc
class __$ProfileRequestServiceConnectionCopyWithImpl<$Res>
    implements _$ProfileRequestServiceConnectionCopyWith<$Res> {
  __$ProfileRequestServiceConnectionCopyWithImpl(this._self, this._then);

  final _ProfileRequestServiceConnection _self;
  final $Res Function(_ProfileRequestServiceConnection) _then;

/// Create a copy of ProfileRequestServiceConnection
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? profileId = null,Object? requestServiceConnectionId = null,Object? email = null,Object? password = null,Object? seerrUserId = freezed,Object? isDefault = null,Object? lastUsedAt = freezed,}) {
  return _then(_ProfileRequestServiceConnection(
profileId: null == profileId ? _self.profileId : profileId // ignore: cast_nullable_to_non_nullable
as String,requestServiceConnectionId: null == requestServiceConnectionId ? _self.requestServiceConnectionId : requestServiceConnectionId // ignore: cast_nullable_to_non_nullable
as String,email: null == email ? _self.email : email // ignore: cast_nullable_to_non_nullable
as String,password: null == password ? _self.password : password // ignore: cast_nullable_to_non_nullable
as String,seerrUserId: freezed == seerrUserId ? _self.seerrUserId : seerrUserId // ignore: cast_nullable_to_non_nullable
as int?,isDefault: null == isDefault ? _self.isDefault : isDefault // ignore: cast_nullable_to_non_nullable
as bool,lastUsedAt: freezed == lastUsedAt ? _self.lastUsedAt : lastUsedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,
  ));
}


}

// dart format on
