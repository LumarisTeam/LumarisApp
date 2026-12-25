// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'map_state.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$CampusPOI {

 String get name; String get description; LatLng get position;
/// Create a copy of CampusPOI
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CampusPOICopyWith<CampusPOI> get copyWith => _$CampusPOICopyWithImpl<CampusPOI>(this as CampusPOI, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as CampusPOI;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CampusPOI&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.description, _this.description) || other.description == _this.description)&&(identical(other.position, _this.position) || other.position == _this.position));
}


@override
int get hashCode {
  final _this = this as CampusPOI;
  return Object.hash(runtimeType,_this.name,_this.description,_this.position);
}

@override
String toString() {
  final _this = this as CampusPOI;
  return 'CampusPOI(name: ${_this.name}, description: ${_this.description}, position: ${_this.position})';
}


}

/// @nodoc
abstract mixin class $CampusPOICopyWith<$Res>  {
  factory $CampusPOICopyWith(CampusPOI value, $Res Function(CampusPOI) _then) = _$CampusPOICopyWithImpl;
@useResult
$Res call({
 String name, String description, LatLng position
});




}
/// @nodoc
class _$CampusPOICopyWithImpl<$Res>
    implements $CampusPOICopyWith<$Res> {
  _$CampusPOICopyWithImpl(this._self, this._then);

  final CampusPOI _self;
  final $Res Function(CampusPOI) _then;

/// Create a copy of CampusPOI
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? name = null,Object? description = null,Object? position = null,}) {
  return _then(CampusPOI(
name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,description: null == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String,position: null == position ? _self.position : position // ignore: cast_nullable_to_non_nullable
as LatLng,
  ));
}

}


/// Adds pattern-matching-related methods to [CampusPOI].
extension CampusPOIPatterns on CampusPOI {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _CampusPOI value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _CampusPOI() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _CampusPOI value)  $default,){
final _that = this;
switch (_that) {
case _CampusPOI():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _CampusPOI value)?  $default,){
final _that = this;
switch (_that) {
case _CampusPOI() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String name,  String description,  LatLng position)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _CampusPOI() when $default != null:
return $default(_that.name,_that.description,_that.position);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String name,  String description,  LatLng position)  $default,) {final _that = this;
switch (_that) {
case _CampusPOI():
return $default(_that.name,_that.description,_that.position);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String name,  String description,  LatLng position)?  $default,) {final _that = this;
switch (_that) {
case _CampusPOI() when $default != null:
return $default(_that.name,_that.description,_that.position);case _:
  return null;

}
}

}

/// @nodoc


class _CampusPOI implements CampusPOI {
  const _CampusPOI({required this.name, required this.description, required this.position});
  

@override final  String name;
@override final  String description;
@override final  LatLng position;

/// Create a copy of CampusPOI
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$CampusPOICopyWith<_CampusPOI> get copyWith => __$CampusPOICopyWithImpl<_CampusPOI>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _CampusPOI&&(identical(other.name, name) || other.name == name)&&(identical(other.description, description) || other.description == description)&&(identical(other.position, position) || other.position == position));
}


@override
int get hashCode {
    return Object.hash(runtimeType,name,description,position);
}

@override
String toString() {
    return 'CampusPOI(name: $name, description: $description, position: $position)';
}


}

/// @nodoc
abstract mixin class _$CampusPOICopyWith<$Res> implements $CampusPOICopyWith<$Res> {
  factory _$CampusPOICopyWith(_CampusPOI value, $Res Function(_CampusPOI) _then) = __$CampusPOICopyWithImpl;
@override @useResult
$Res call({
 String name, String description, LatLng position
});




}
/// @nodoc
class __$CampusPOICopyWithImpl<$Res>
    implements _$CampusPOICopyWith<$Res> {
  __$CampusPOICopyWithImpl(this._self, this._then);

  final _CampusPOI _self;
  final $Res Function(_CampusPOI) _then;

/// Create a copy of CampusPOI
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? name = null,Object? description = null,Object? position = null,}) {
  return _then(_CampusPOI(
name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,description: null == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String,position: null == position ? _self.position : position // ignore: cast_nullable_to_non_nullable
as LatLng,
  ));
}


}

/// @nodoc
mixin _$MapState {

 LatLng? get currentLocation; bool get isLoadingLocation; bool get isLoadingPOIs; List<CampusPOI> get campusPOIs; String get searchQuery;
/// Create a copy of MapState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$MapStateCopyWith<MapState> get copyWith => _$MapStateCopyWithImpl<MapState>(this as MapState, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as MapState;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is MapState&&(identical(other.currentLocation, _this.currentLocation) || other.currentLocation == _this.currentLocation)&&(identical(other.isLoadingLocation, _this.isLoadingLocation) || other.isLoadingLocation == _this.isLoadingLocation)&&(identical(other.isLoadingPOIs, _this.isLoadingPOIs) || other.isLoadingPOIs == _this.isLoadingPOIs)&&const DeepCollectionEquality().equals(other.campusPOIs, _this.campusPOIs)&&(identical(other.searchQuery, _this.searchQuery) || other.searchQuery == _this.searchQuery));
}


@override
int get hashCode {
  final _this = this as MapState;
  return Object.hash(runtimeType,_this.currentLocation,_this.isLoadingLocation,_this.isLoadingPOIs,const DeepCollectionEquality().hash(_this.campusPOIs),_this.searchQuery);
}

@override
String toString() {
  final _this = this as MapState;
  return 'MapState(currentLocation: ${_this.currentLocation}, isLoadingLocation: ${_this.isLoadingLocation}, isLoadingPOIs: ${_this.isLoadingPOIs}, campusPOIs: ${_this.campusPOIs}, searchQuery: ${_this.searchQuery})';
}


}

/// @nodoc
abstract mixin class $MapStateCopyWith<$Res>  {
  factory $MapStateCopyWith(MapState value, $Res Function(MapState) _then) = _$MapStateCopyWithImpl;
@useResult
$Res call({
 LatLng? currentLocation, bool isLoadingLocation, bool isLoadingPOIs, List<CampusPOI> campusPOIs, String searchQuery
});




}
/// @nodoc
class _$MapStateCopyWithImpl<$Res>
    implements $MapStateCopyWith<$Res> {
  _$MapStateCopyWithImpl(this._self, this._then);

  final MapState _self;
  final $Res Function(MapState) _then;

/// Create a copy of MapState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? currentLocation = freezed,Object? isLoadingLocation = null,Object? isLoadingPOIs = null,Object? campusPOIs = null,Object? searchQuery = null,}) {
  return _then(MapState(
currentLocation: freezed == currentLocation ? _self.currentLocation : currentLocation // ignore: cast_nullable_to_non_nullable
as LatLng?,isLoadingLocation: null == isLoadingLocation ? _self.isLoadingLocation : isLoadingLocation // ignore: cast_nullable_to_non_nullable
as bool,isLoadingPOIs: null == isLoadingPOIs ? _self.isLoadingPOIs : isLoadingPOIs // ignore: cast_nullable_to_non_nullable
as bool,campusPOIs: null == campusPOIs ? _self.campusPOIs : campusPOIs // ignore: cast_nullable_to_non_nullable
as List<CampusPOI>,searchQuery: null == searchQuery ? _self.searchQuery : searchQuery // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [MapState].
extension MapStatePatterns on MapState {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _MapState value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _MapState() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _MapState value)  $default,){
final _that = this;
switch (_that) {
case _MapState():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _MapState value)?  $default,){
final _that = this;
switch (_that) {
case _MapState() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( LatLng? currentLocation,  bool isLoadingLocation,  bool isLoadingPOIs,  List<CampusPOI> campusPOIs,  String searchQuery)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _MapState() when $default != null:
return $default(_that.currentLocation,_that.isLoadingLocation,_that.isLoadingPOIs,_that.campusPOIs,_that.searchQuery);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( LatLng? currentLocation,  bool isLoadingLocation,  bool isLoadingPOIs,  List<CampusPOI> campusPOIs,  String searchQuery)  $default,) {final _that = this;
switch (_that) {
case _MapState():
return $default(_that.currentLocation,_that.isLoadingLocation,_that.isLoadingPOIs,_that.campusPOIs,_that.searchQuery);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( LatLng? currentLocation,  bool isLoadingLocation,  bool isLoadingPOIs,  List<CampusPOI> campusPOIs,  String searchQuery)?  $default,) {final _that = this;
switch (_that) {
case _MapState() when $default != null:
return $default(_that.currentLocation,_that.isLoadingLocation,_that.isLoadingPOIs,_that.campusPOIs,_that.searchQuery);case _:
  return null;

}
}

}

/// @nodoc


class _MapState implements MapState {
  const _MapState({this.currentLocation, this.isLoadingLocation = false, this.isLoadingPOIs = false,  List<CampusPOI> campusPOIs = const <CampusPOI>[], this.searchQuery = ''}): _campusPOIs = campusPOIs;
  

@override final  LatLng? currentLocation;
@override@JsonKey() final  bool isLoadingLocation;
@override@JsonKey() final  bool isLoadingPOIs;
 final  List<CampusPOI> _campusPOIs;
@override@JsonKey() List<CampusPOI> get campusPOIs {
  if (_campusPOIs is EqualUnmodifiableListView) return _campusPOIs;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_campusPOIs);
}

@override@JsonKey() final  String searchQuery;

/// Create a copy of MapState
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$MapStateCopyWith<_MapState> get copyWith => __$MapStateCopyWithImpl<_MapState>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _MapState&&(identical(other.currentLocation, currentLocation) || other.currentLocation == currentLocation)&&(identical(other.isLoadingLocation, isLoadingLocation) || other.isLoadingLocation == isLoadingLocation)&&(identical(other.isLoadingPOIs, isLoadingPOIs) || other.isLoadingPOIs == isLoadingPOIs)&&const DeepCollectionEquality().equals(other.campusPOIs, _campusPOIs)&&(identical(other.searchQuery, searchQuery) || other.searchQuery == searchQuery));
}


@override
int get hashCode {
    return Object.hash(runtimeType,currentLocation,isLoadingLocation,isLoadingPOIs,const DeepCollectionEquality().hash(_campusPOIs),searchQuery);
}

@override
String toString() {
    return 'MapState(currentLocation: $currentLocation, isLoadingLocation: $isLoadingLocation, isLoadingPOIs: $isLoadingPOIs, campusPOIs: $campusPOIs, searchQuery: $searchQuery)';
}


}

/// @nodoc
abstract mixin class _$MapStateCopyWith<$Res> implements $MapStateCopyWith<$Res> {
  factory _$MapStateCopyWith(_MapState value, $Res Function(_MapState) _then) = __$MapStateCopyWithImpl;
@override @useResult
$Res call({
 LatLng? currentLocation, bool isLoadingLocation, bool isLoadingPOIs, List<CampusPOI> campusPOIs, String searchQuery
});




}
/// @nodoc
class __$MapStateCopyWithImpl<$Res>
    implements _$MapStateCopyWith<$Res> {
  __$MapStateCopyWithImpl(this._self, this._then);

  final _MapState _self;
  final $Res Function(_MapState) _then;

/// Create a copy of MapState
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? currentLocation = freezed,Object? isLoadingLocation = null,Object? isLoadingPOIs = null,Object? campusPOIs = null,Object? searchQuery = null,}) {
  return _then(_MapState(
currentLocation: freezed == currentLocation ? _self.currentLocation : currentLocation // ignore: cast_nullable_to_non_nullable
as LatLng?,isLoadingLocation: null == isLoadingLocation ? _self.isLoadingLocation : isLoadingLocation // ignore: cast_nullable_to_non_nullable
as bool,isLoadingPOIs: null == isLoadingPOIs ? _self.isLoadingPOIs : isLoadingPOIs // ignore: cast_nullable_to_non_nullable
as bool,campusPOIs: null == campusPOIs ? _self._campusPOIs : campusPOIs // ignore: cast_nullable_to_non_nullable
as List<CampusPOI>,searchQuery: null == searchQuery ? _self.searchQuery : searchQuery // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

// dart format on
