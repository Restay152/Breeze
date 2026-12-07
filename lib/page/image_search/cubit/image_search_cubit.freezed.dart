// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'image_search_cubit.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$ImageSearchState {

 ImageSearchPhase get phase; SearchImage? get image; String? get jobId; String? get error; bool get strict; bool get resize; bool get partial; List<ImageSearchItem> get items; List<String> get warnings;
/// Create a copy of ImageSearchState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ImageSearchStateCopyWith<ImageSearchState> get copyWith => _$ImageSearchStateCopyWithImpl<ImageSearchState>(this as ImageSearchState, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as ImageSearchState;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ImageSearchState&&(identical(other.phase, _this.phase) || other.phase == _this.phase)&&(identical(other.image, _this.image) || other.image == _this.image)&&(identical(other.jobId, _this.jobId) || other.jobId == _this.jobId)&&(identical(other.error, _this.error) || other.error == _this.error)&&(identical(other.strict, _this.strict) || other.strict == _this.strict)&&(identical(other.resize, _this.resize) || other.resize == _this.resize)&&(identical(other.partial, _this.partial) || other.partial == _this.partial)&&const DeepCollectionEquality().equals(other.items, _this.items)&&const DeepCollectionEquality().equals(other.warnings, _this.warnings));
}


@override
int get hashCode {
  final _this = this as ImageSearchState;
  return Object.hash(runtimeType,_this.phase,_this.image,_this.jobId,_this.error,_this.strict,_this.resize,_this.partial,const DeepCollectionEquality().hash(_this.items),const DeepCollectionEquality().hash(_this.warnings));
}

@override
String toString() {
  final _this = this as ImageSearchState;
  return 'ImageSearchState(phase: ${_this.phase}, image: ${_this.image}, jobId: ${_this.jobId}, error: ${_this.error}, strict: ${_this.strict}, resize: ${_this.resize}, partial: ${_this.partial}, items: ${_this.items}, warnings: ${_this.warnings})';
}


}

/// @nodoc
abstract mixin class $ImageSearchStateCopyWith<$Res>  {
  factory $ImageSearchStateCopyWith(ImageSearchState value, $Res Function(ImageSearchState) _then) = _$ImageSearchStateCopyWithImpl;
@useResult
$Res call({
 ImageSearchPhase phase, SearchImage? image, String? jobId, String? error, bool strict, bool resize, bool partial, List<ImageSearchItem> items, List<String> warnings
});




}
/// @nodoc
class _$ImageSearchStateCopyWithImpl<$Res>
    implements $ImageSearchStateCopyWith<$Res> {
  _$ImageSearchStateCopyWithImpl(this._self, this._then);

  final ImageSearchState _self;
  final $Res Function(ImageSearchState) _then;

/// Create a copy of ImageSearchState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? phase = null,Object? image = freezed,Object? jobId = freezed,Object? error = freezed,Object? strict = null,Object? resize = null,Object? partial = null,Object? items = null,Object? warnings = null,}) {
  return _then(ImageSearchState(
phase: null == phase ? _self.phase : phase // ignore: cast_nullable_to_non_nullable
as ImageSearchPhase,image: freezed == image ? _self.image : image // ignore: cast_nullable_to_non_nullable
as SearchImage?,jobId: freezed == jobId ? _self.jobId : jobId // ignore: cast_nullable_to_non_nullable
as String?,error: freezed == error ? _self.error : error // ignore: cast_nullable_to_non_nullable
as String?,strict: null == strict ? _self.strict : strict // ignore: cast_nullable_to_non_nullable
as bool,resize: null == resize ? _self.resize : resize // ignore: cast_nullable_to_non_nullable
as bool,partial: null == partial ? _self.partial : partial // ignore: cast_nullable_to_non_nullable
as bool,items: null == items ? _self.items : items // ignore: cast_nullable_to_non_nullable
as List<ImageSearchItem>,warnings: null == warnings ? _self.warnings : warnings // ignore: cast_nullable_to_non_nullable
as List<String>,
  ));
}

}


/// Adds pattern-matching-related methods to [ImageSearchState].
extension ImageSearchStatePatterns on ImageSearchState {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ImageSearchState value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ImageSearchState() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ImageSearchState value)  $default,){
final _that = this;
switch (_that) {
case _ImageSearchState():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ImageSearchState value)?  $default,){
final _that = this;
switch (_that) {
case _ImageSearchState() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( ImageSearchPhase phase,  SearchImage? image,  String? jobId,  String? error,  bool strict,  bool resize,  bool partial,  List<ImageSearchItem> items,  List<String> warnings)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ImageSearchState() when $default != null:
return $default(_that.phase,_that.image,_that.jobId,_that.error,_that.strict,_that.resize,_that.partial,_that.items,_that.warnings);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( ImageSearchPhase phase,  SearchImage? image,  String? jobId,  String? error,  bool strict,  bool resize,  bool partial,  List<ImageSearchItem> items,  List<String> warnings)  $default,) {final _that = this;
switch (_that) {
case _ImageSearchState():
return $default(_that.phase,_that.image,_that.jobId,_that.error,_that.strict,_that.resize,_that.partial,_that.items,_that.warnings);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( ImageSearchPhase phase,  SearchImage? image,  String? jobId,  String? error,  bool strict,  bool resize,  bool partial,  List<ImageSearchItem> items,  List<String> warnings)?  $default,) {final _that = this;
switch (_that) {
case _ImageSearchState() when $default != null:
return $default(_that.phase,_that.image,_that.jobId,_that.error,_that.strict,_that.resize,_that.partial,_that.items,_that.warnings);case _:
  return null;

}
}

}

/// @nodoc


class _ImageSearchState implements ImageSearchState {
  const _ImageSearchState({this.phase = ImageSearchPhase.idle, this.image, this.jobId, this.error, this.strict = false, this.resize = true, this.partial = false,  List<ImageSearchItem> items = const [],  List<String> warnings = const []}): _items = items,_warnings = warnings;
  

@override@JsonKey() final  ImageSearchPhase phase;
@override final  SearchImage? image;
@override final  String? jobId;
@override final  String? error;
@override@JsonKey() final  bool strict;
@override@JsonKey() final  bool resize;
@override@JsonKey() final  bool partial;
 final  List<ImageSearchItem> _items;
@override@JsonKey() List<ImageSearchItem> get items {
  if (_items is EqualUnmodifiableListView) return _items;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_items);
}

 final  List<String> _warnings;
@override@JsonKey() List<String> get warnings {
  if (_warnings is EqualUnmodifiableListView) return _warnings;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_warnings);
}


/// Create a copy of ImageSearchState
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ImageSearchStateCopyWith<_ImageSearchState> get copyWith => __$ImageSearchStateCopyWithImpl<_ImageSearchState>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ImageSearchState&&(identical(other.phase, phase) || other.phase == phase)&&(identical(other.image, image) || other.image == image)&&(identical(other.jobId, jobId) || other.jobId == jobId)&&(identical(other.error, error) || other.error == error)&&(identical(other.strict, strict) || other.strict == strict)&&(identical(other.resize, resize) || other.resize == resize)&&(identical(other.partial, partial) || other.partial == partial)&&const DeepCollectionEquality().equals(other.items, _items)&&const DeepCollectionEquality().equals(other.warnings, _warnings));
}


@override
int get hashCode {
    return Object.hash(runtimeType,phase,image,jobId,error,strict,resize,partial,const DeepCollectionEquality().hash(_items),const DeepCollectionEquality().hash(_warnings));
}

@override
String toString() {
    return 'ImageSearchState(phase: $phase, image: $image, jobId: $jobId, error: $error, strict: $strict, resize: $resize, partial: $partial, items: $items, warnings: $warnings)';
}


}

/// @nodoc
abstract mixin class _$ImageSearchStateCopyWith<$Res> implements $ImageSearchStateCopyWith<$Res> {
  factory _$ImageSearchStateCopyWith(_ImageSearchState value, $Res Function(_ImageSearchState) _then) = __$ImageSearchStateCopyWithImpl;
@override @useResult
$Res call({
 ImageSearchPhase phase, SearchImage? image, String? jobId, String? error, bool strict, bool resize, bool partial, List<ImageSearchItem> items, List<String> warnings
});




}
/// @nodoc
class __$ImageSearchStateCopyWithImpl<$Res>
    implements _$ImageSearchStateCopyWith<$Res> {
  __$ImageSearchStateCopyWithImpl(this._self, this._then);

  final _ImageSearchState _self;
  final $Res Function(_ImageSearchState) _then;

/// Create a copy of ImageSearchState
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? phase = null,Object? image = freezed,Object? jobId = freezed,Object? error = freezed,Object? strict = null,Object? resize = null,Object? partial = null,Object? items = null,Object? warnings = null,}) {
  return _then(_ImageSearchState(
phase: null == phase ? _self.phase : phase // ignore: cast_nullable_to_non_nullable
as ImageSearchPhase,image: freezed == image ? _self.image : image // ignore: cast_nullable_to_non_nullable
as SearchImage?,jobId: freezed == jobId ? _self.jobId : jobId // ignore: cast_nullable_to_non_nullable
as String?,error: freezed == error ? _self.error : error // ignore: cast_nullable_to_non_nullable
as String?,strict: null == strict ? _self.strict : strict // ignore: cast_nullable_to_non_nullable
as bool,resize: null == resize ? _self.resize : resize // ignore: cast_nullable_to_non_nullable
as bool,partial: null == partial ? _self.partial : partial // ignore: cast_nullable_to_non_nullable
as bool,items: null == items ? _self._items : items // ignore: cast_nullable_to_non_nullable
as List<ImageSearchItem>,warnings: null == warnings ? _self._warnings : warnings // ignore: cast_nullable_to_non_nullable
as List<String>,
  ));
}


}

// dart format on
