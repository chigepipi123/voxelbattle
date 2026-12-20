class_name VoxelMaterials
extends RefCounted
## 体素世界写实材质：PBR 不透明块着色器（按 tile 区分粗糙度/金属度/高光）+ 水面/金属常量。

const VOXEL_SHADER_CODE := "shader_type spatial;\nrender_mode cull_back, diffuse_burley, specular_schlick_ggx;\n\n// 写实 PBR 体素材质：图集反照率 × 顶点色（面朝向明暗 × 顶点 AO），\n// 并按图集 tile 索引给出不同粗糙度 / 金属度 / 高光响应。\nuniform sampler2D atlas_tex : source_color, filter_nearest_mipmap, repeat_disable;\n\nvoid fragment() {\n\tvec4 tex = texture(atlas_tex, UV);\n\tvec2 tcell = floor(UV * 16.0);\n\tfloat tid = tcell.x + tcell.y * 16.0;\n\t// 默认：石材/砖/瓦/土/草/叶/布 粗糙 0.88-0.95\n\tfloat rough = 0.92;\n\tfloat metal = 0.0;\n\tfloat spec = 0.38;\n\tif (tid > 15.5 && tid < 16.5) {\n\t\t// mud 16：湿泥，带水光\n\t\trough = 0.34; metal = 0.03; spec = 0.62;\n\t} else if (tid > 26.5 && tid < 28.5) {\n\t\t// deep_mud 27 / wet_dirt 28：烂泥、湿土\n\t\trough = (tid < 27.5) ? 0.27 : 0.40; metal = 0.04; spec = 0.68;\n\t} else if (tid > 12.5 && tid < 13.5) {\n\t\t// gravel 13：潮湿碎石\n\t\trough = 0.60; spec = 0.48;\n\t} else if (tid > 3.5 && tid < 4.5 || tid > 11.5 && tid < 12.5) {\n\t\t// cobble 4 / mossy 12：潮湿旧石（微微反光）\n\t\trough = 0.70; spec = 0.50;\n\t} else if (tid > 2.5 && tid < 3.5 || tid > 10.5 && tid < 11.5 || tid > 14.5 && tid < 15.5 || tid > 16.5 && tid < 18.5 || tid > 20.5 && tid < 21.5) {\n\t\t// stone 3 / brick 11 / basalt 15 / plaster 17 / terracotta 18 / roof 21\n\t\trough = 0.88; spec = 0.40;\n\t} else if (tid > 6.5 && tid < 9.5 || tid > 13.5 && tid < 14.5) {\n\t\t// planks 7 / log 8,9 / dark_planks 14：旧木\n\t\trough = 0.86; spec = 0.35;\n\t} else if (tid > 19.5 && tid < 20.5) {\n\t\t// metal 20：锈铁\n\t\trough = 0.42; metal = 0.65; spec = 0.55;\n\t} else if (tid > 21.5 && tid < 22.5) {\n\t\t// glass 22：破损脏玻璃\n\t\trough = 0.18; metal = 0.15; spec = 0.75;\n\t} else if (tid > 22.5 && tid < 25.5) {\n\t\t// cloth 23-25\n\t\trough = 0.95; spec = 0.25;\n\t} else if (tid > 25.5 && tid < 26.5) {\n\t\t// scorched 26：焦土（余烬微光以自发光近似）\n\t\trough = 0.80; spec = 0.40;\n\t}\n\tvec3 base_col = tex.rgb * COLOR.rgb;\n\t// 湿面略微压暗并保留冷色反光（雨湿质感）\n\tif (rough < 0.45) {\n\t\tbase_col *= 0.92;\n\t}\n\tALBEDO = base_col;\n\tROUGHNESS = rough;\n\tMETALLIC = metal;\n\tSPECULAR = spec;\n}"

const WATER_ROUGHNESS := 0.07
const WATER_METALLIC := 0.22


static func make_voxel_material(atlas: Texture2D) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = VOXEL_SHADER_CODE
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("atlas_tex", atlas)
	return m