class_name VtfLoader
extends RefCounted
## Decodes Valve Texture Format (.vtf) buffers into Godot ImageTextures.
## Supports DXT1/3/5, RGBA8888, ABGR8888, RGB888, BGR888, BGRA8888 and BGRX8888.

const VTF_MAGIC := 0x00465456  # "VTF\0" little-endian
const FMT_RGBA8888 := 0
const FMT_ABGR8888 := 1
const FMT_RGB888 := 2
const FMT_BGR888 := 3
const FMT_BGRA8888 := 12
const FMT_DXT1 := 13
const FMT_DXT3 := 14
const FMT_DXT5 := 15
const FMT_BGRX8888 := 16
const FMT_DXT1_ALPHA := 20


static func load_from_buffer(data: PackedByteArray) -> ImageTexture:
	if data.size() < 64:
		return null
	if data.decode_u32(0) != VTF_MAGIC:
		return null
	var ver_major := data.decode_u32(4)
	if ver_major != 7:
		return null
	var width := data.decode_u16(20)
	var height := data.decode_u16(22)
	var high_res_fmt := data.decode_s32(52)
	if width <= 0 or height <= 0 or width > 4096 or height > 4096:
		return null

	var mip_bytes := _mip_byte_size(width, height, high_res_fmt)
	if mip_bytes <= 0 or data.size() < mip_bytes + 64:
		return null

	# Highest-resolution mipmap sits at the very end of the VTF file.
	var payload := data.slice(data.size() - mip_bytes, data.size())
	var img := _build_image(width, height, high_res_fmt, payload)
	if img == null:
		return null
	if not img.is_compressed():
		img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _mip_byte_size(w: int, h: int, fmt: int) -> int:
	match fmt:
		FMT_DXT1, FMT_DXT1_ALPHA:
			return maxi(1, (w + 3) / 4) * maxi(1, (h + 3) / 4) * 8
		FMT_DXT3, FMT_DXT5:
			return maxi(1, (w + 3) / 4) * maxi(1, (h + 3) / 4) * 16
		FMT_RGBA8888, FMT_ABGR8888, FMT_BGRA8888, FMT_BGRX8888:
			return w * h * 4
		FMT_RGB888, FMT_BGR888:
			return w * h * 3
	return -1


static func _build_image(w: int, h: int, fmt: int, payload: PackedByteArray) -> Image:
	match fmt:
		FMT_DXT1, FMT_DXT1_ALPHA:
			return Image.create_from_data(w, h, false, Image.FORMAT_DXT1, payload)
		FMT_DXT3:
			return Image.create_from_data(w, h, false, Image.FORMAT_DXT3, payload)
		FMT_DXT5:
			return Image.create_from_data(w, h, false, Image.FORMAT_DXT5, payload)
		FMT_RGBA8888:
			return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, payload)
		FMT_RGB888:
			return Image.create_from_data(w, h, false, Image.FORMAT_RGB8, payload)
		FMT_ABGR8888:
			var rgba := PackedByteArray()
			rgba.resize(w * h * 4)
			for i in w * h:
				var p := i * 4
				rgba[p] = payload[p + 3]
				rgba[p + 1] = payload[p + 2]
				rgba[p + 2] = payload[p + 1]
				rgba[p + 3] = payload[p]
			return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, rgba)
		FMT_BGR888:
			var rgb := PackedByteArray()
			rgb.resize(w * h * 3)
			for i in w * h:
				var p := i * 3
				rgb[p] = payload[p + 2]
				rgb[p + 1] = payload[p + 1]
				rgb[p + 2] = payload[p]
			return Image.create_from_data(w, h, false, Image.FORMAT_RGB8, rgb)
		FMT_BGRA8888, FMT_BGRX8888:
			var rgba := PackedByteArray()
			rgba.resize(w * h * 4)
			var force_opaque := fmt == FMT_BGRX8888
			for i in w * h:
				var p := i * 4
				rgba[p] = payload[p + 2]
				rgba[p + 1] = payload[p + 1]
				rgba[p + 2] = payload[p]
				rgba[p + 3] = 255 if force_opaque else payload[p + 3]
			return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, rgba)
	return null
