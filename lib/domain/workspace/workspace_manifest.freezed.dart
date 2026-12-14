// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'workspace_manifest.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$WorkspaceManifest {

 String get format; int get schemaVersion; String get id; String get name; String? get description; DeploymentType get deployment; DateTime get createdAt;
/// Create a copy of WorkspaceManifest
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$WorkspaceManifestCopyWith<WorkspaceManifest> get copyWith => _$WorkspaceManifestCopyWithImpl<WorkspaceManifest>(this as WorkspaceManifest, _$identity);

  /// Serializes this WorkspaceManifest to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as WorkspaceManifest;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is WorkspaceManifest&&(identical(other.format, _this.format) || other.format == _this.format)&&(identical(other.schemaVersion, _this.schemaVersion) || other.schemaVersion == _this.schemaVersion)&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.description, _this.description) || other.description == _this.description)&&(identical(other.deployment, _this.deployment) || other.deployment == _this.deployment)&&(identical(other.createdAt, _this.createdAt) || other.createdAt == _this.createdAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as WorkspaceManifest;
  return Object.hash(runtimeType,_this.format,_this.schemaVersion,_this.id,_this.name,_this.description,_this.deployment,_this.createdAt);
}

@override
String toString() {
  final _this = this as WorkspaceManifest;
  return 'WorkspaceManifest(format: ${_this.format}, schemaVersion: ${_this.schemaVersion}, id: ${_this.id}, name: ${_this.name}, description: ${_this.description}, deployment: ${_this.deployment}, createdAt: ${_this.createdAt})';
}


}

/// @nodoc
abstract mixin class $WorkspaceManifestCopyWith<$Res>  {
  factory $WorkspaceManifestCopyWith(WorkspaceManifest value, $Res Function(WorkspaceManifest) _then) = _$WorkspaceManifestCopyWithImpl;
@useResult
$Res call({
 String format, int schemaVersion, String id, String name, String? description, DeploymentType deployment, DateTime createdAt
});




}
/// @nodoc
class _$WorkspaceManifestCopyWithImpl<$Res>
    implements $WorkspaceManifestCopyWith<$Res> {
  _$WorkspaceManifestCopyWithImpl(this._self, this._then);

  final WorkspaceManifest _self;
  final $Res Function(WorkspaceManifest) _then;

/// Create a copy of WorkspaceManifest
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? format = null,Object? schemaVersion = null,Object? id = null,Object? name = null,Object? description = freezed,Object? deployment = null,Object? createdAt = null,}) {
  return _then(WorkspaceManifest(
format: null == format ? _self.format : format // ignore: cast_nullable_to_non_nullable
as String,schemaVersion: null == schemaVersion ? _self.schemaVersion : schemaVersion // ignore: cast_nullable_to_non_nullable
as int,id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,description: freezed == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String?,deployment: null == deployment ? _self.deployment : deployment // ignore: cast_nullable_to_non_nullable
as DeploymentType,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,
  ));
}

}


/// Adds pattern-matching-related methods to [WorkspaceManifest].
extension WorkspaceManifestPatterns on WorkspaceManifest {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _WorkspaceManifest value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _WorkspaceManifest() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _WorkspaceManifest value)  $default,){
final _that = this;
switch (_that) {
case _WorkspaceManifest():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _WorkspaceManifest value)?  $default,){
final _that = this;
switch (_that) {
case _WorkspaceManifest() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String format,  int schemaVersion,  String id,  String name,  String? description,  DeploymentType deployment,  DateTime createdAt)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _WorkspaceManifest() when $default != null:
return $default(_that.format,_that.schemaVersion,_that.id,_that.name,_that.description,_that.deployment,_that.createdAt);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String format,  int schemaVersion,  String id,  String name,  String? description,  DeploymentType deployment,  DateTime createdAt)  $default,) {final _that = this;
switch (_that) {
case _WorkspaceManifest():
return $default(_that.format,_that.schemaVersion,_that.id,_that.name,_that.description,_that.deployment,_that.createdAt);case _:
  throw StateError('Unexpected subclass');

}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String format,  int schemaVersion,  String id,  String name,  String? description,  DeploymentType deployment,  DateTime createdAt)?  $default,) {final _that = this;
switch (_that) {
case _WorkspaceManifest() when $default != null:
return $default(_that.format,_that.schemaVersion,_that.id,_that.name,_that.description,_that.deployment,_that.createdAt);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _WorkspaceManifest implements WorkspaceManifest {
  const _WorkspaceManifest({this.format = WorkspaceManifest.formatId, this.schemaVersion = WorkspaceManifest.currentSchemaVersion, required this.id, required this.name, this.description, required this.deployment, required this.createdAt});
  factory _WorkspaceManifest.fromJson(Map<String, dynamic> json) => _$WorkspaceManifestFromJson(json);

@override@JsonKey() final  String format;
@override@JsonKey() final  int schemaVersion;
@override final  String id;
@override final  String name;
@override final  String? description;
@override final  DeploymentType deployment;
@override final  DateTime createdAt;

/// Create a copy of WorkspaceManifest
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$WorkspaceManifestCopyWith<_WorkspaceManifest> get copyWith => __$WorkspaceManifestCopyWithImpl<_WorkspaceManifest>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$WorkspaceManifestToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _WorkspaceManifest&&(identical(other.format, format) || other.format == format)&&(identical(other.schemaVersion, schemaVersion) || other.schemaVersion == schemaVersion)&&(identical(other.id, id) || other.id == id)&&(identical(other.name, name) || other.name == name)&&(identical(other.description, description) || other.description == description)&&(identical(other.deployment, deployment) || other.deployment == deployment)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,format,schemaVersion,id,name,description,deployment,createdAt);
}

@override
String toString() {
    return 'WorkspaceManifest(format: $format, schemaVersion: $schemaVersion, id: $id, name: $name, description: $description, deployment: $deployment, createdAt: $createdAt)';
}


}

/// @nodoc
abstract mixin class _$WorkspaceManifestCopyWith<$Res> implements $WorkspaceManifestCopyWith<$Res> {
  factory _$WorkspaceManifestCopyWith(_WorkspaceManifest value, $Res Function(_WorkspaceManifest) _then) = __$WorkspaceManifestCopyWithImpl;
@override @useResult
$Res call({
 String format, int schemaVersion, String id, String name, String? description, DeploymentType deployment, DateTime createdAt
});




}
/// @nodoc
class __$WorkspaceManifestCopyWithImpl<$Res>
    implements _$WorkspaceManifestCopyWith<$Res> {
  __$WorkspaceManifestCopyWithImpl(this._self, this._then);

  final _WorkspaceManifest _self;
  final $Res Function(_WorkspaceManifest) _then;

/// Create a copy of WorkspaceManifest
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? format = null,Object? schemaVersion = null,Object? id = null,Object? name = null,Object? description = freezed,Object? deployment = null,Object? createdAt = null,}) {
  return _then(_WorkspaceManifest(
format: null == format ? _self.format : format // ignore: cast_nullable_to_non_nullable
as String,schemaVersion: null == schemaVersion ? _self.schemaVersion : schemaVersion // ignore: cast_nullable_to_non_nullable
as int,id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,description: freezed == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String?,deployment: null == deployment ? _self.deployment : deployment // ignore: cast_nullable_to_non_nullable
as DeploymentType,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,
  ));
}


}

// dart format on
