class_name Units
extends RefCounted
## Unit and axis conversion between Godot and Unreal Engine.
##
## Godot: meters, right-handed, Y up, forward = -Z.
## Unreal: centimeters, left-handed, Z up, forward = +X, right = +Y.
## Everything in this project is authored in meters / Godot axes. Use these
## helpers whenever positions or rotations are written out for the UE port.

const UE_CM_PER_METER := 100.0


static func godot_to_unreal_position(v: Vector3) -> Vector3:
	return Vector3(-v.z, v.x, v.y) * UE_CM_PER_METER


static func unreal_to_godot_position(v: Vector3) -> Vector3:
	return Vector3(v.y, v.z, -v.x) / UE_CM_PER_METER


## Godot yaw (radians around +Y, 0 = facing -Z) -> Unreal yaw (degrees around +Z, 0 = facing +X).
static func godot_yaw_to_unreal_yaw(yaw_radians: float) -> float:
	return -rad_to_deg(yaw_radians)


static func unreal_yaw_to_godot_yaw(yaw_degrees: float) -> float:
	return -deg_to_rad(yaw_degrees)
