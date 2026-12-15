extends Node3D

const HIDE_SCALE := Vector3(0.001, 0.001, 0.001)

@onready var skel: Skeleton3D = $CharacterArmature/Skeleton3D
var hidden_bones: PackedInt32Array = []

func _ready() -> void:
	for i in skel.get_bone_count():
		var low: String = skel.get_bone_name(i).to_lower()
		if "Hand" in low or "Arm" in low or "Shoulder.L" in low or "Wrist" in low or "PT" in low:
			hidden_bones.append(i)
	print("Hidden hand bones: ", hidden_bones.size())
	for i in skel.get_bone_count():
		print(skel.get_bone_name(i))

func _process(delta: float) -> void:
	for i in hidden_bones:
		skel.set_bone_pose_scale(i, HIDE_SCALE)
