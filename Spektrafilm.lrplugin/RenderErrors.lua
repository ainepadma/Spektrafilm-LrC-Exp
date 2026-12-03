-- The worker logs the original exception. Translate known messages at the
-- display boundary, keeping library diagnostics, filenames and paths intact.
local Language = require "Language"
local messages = {
    ["The engine produced an invalid film/paper color table."]="胶片与相纸的色彩查找表无效。",
    ["Film has no usable spectral printing density."]="这款胶片没有可用的光谱印相密度。",
    ["Insufficient spectral samples for a Cineon colour matrix."]="光谱样本不足，无法计算 Cineon 色彩矩阵。",
    ["Cineon DI requires a negative film."]="Cineon DI 需要使用负片。",
    ["Film has insufficient negative contrast for Cineon DI."]="这款胶片的负片反差不足以生成 Cineon DI。",
    ["Nonfinite stock latitude response."]="胶片宽容度响应包含无效数值。",
    ["No usable contrast for this film/print combination."]="这套胶片与相纸组合没有可用的反差。",
    ["Region center must be in the range 0–1."]="局部检查的中心坐标必须在 0 至 1 之间。",
    ["Film format must be positive."]="胶片画幅必须大于零。",
    ["A native-resolution region requires an unsigned 16-bit RGB TIFF."]="原尺寸局部检查需要无符号 16 位 RGB TIFF。",
    ["Divider position must be between 0 and 100."]="分割位置必须在 0 至 100 之间。",
    ["Before and after comparison requires matching image geometry."]="对比图像的尺寸和方向必须一致。",
    ["The engine returned an invalid reprint."]="引擎返回了无效的重新印相结果。",
    ["Paper color must be an sRGB hex value, e.g. #F7F3E9."]="纸色需要使用十六进制 sRGB 色值，例如 #F7F3E9。",
    ["Choose a different name or folder: the target is an original photo."]="目标位置是原始照片，请更换文件名或目录。",
    ["A preview box requires a preview JPEG or PNG."]="预览区域需要 JPEG 或 PNG 预览图。",
    ["Output must be TIFF, JPEG or PNG."]="输出格式需要选择 TIFF、JPEG 或 PNG。",
    ["A Cineon intermediate must be saved as a 16-bit TIFF."]="Cineon 中间片需要保存为 16 位 TIFF。",
    ["Export Cineon negatives individually."]="请逐张导出 Cineon 负片。",
    ["Non-finite image samples."]="图像包含无效的像素值。",
    ["Preview box must be WIDTHxHEIGHT."]="预览区域应写为 宽x高。",
    ["Preview box dimensions must be 64–4096 pixels."]="预览区域宽高必须在 64 至 4096 像素之间。",
    ["A tone curve needs 2–256 points."]="曲线需要 2 至 256 个控制点。",
    ["Curve points must be [input, output] pairs."]="每个曲线点都需要输入值和输出值。",
    ["Curve input values must strictly increase."]="曲线控制点的输入值必须递增。",
    ["A curve must span inputs 0 to 1."]="曲线需要覆盖从 0 到 1 的输入范围。",
    ["The film and print stock use incompatible color channels."]="这款胶片与相纸的色彩通道不兼容。",
    ["Invalid request fragments."]="渲染请求片段无效。",
    ["Invalid request size."]="渲染请求大小无效。",
    ["The installed engine has no usable film or paper profiles."]="当前引擎没有可用的胶片或相纸配置。",
    ["Input must be a 16-bit RGB TIFF rendered by Lightroom."]="输入必须是由 Lightroom 渲染的 16 位 RGB TIFF。",
    ["Input samples must be unsigned 16-bit integers."]="输入像素必须是无符号 16 位整数。",
    ["Invalid TIFF orientation."]="TIFF 的图像方向无效。",
    ["Unknown film or paper. Use the 'profiles' command for valid IDs."]="胶片或相纸不存在，请重新选择。",
    ["JPEG quality must be between 1 and 100."]="JPEG 品质必须在 1 至 100 之间。",
    ["Draft rendering requires a display proof."]="快览模式需要显示用预览图。",
    ["A stock swatch requires a single fast-color frame."]="试样需要单张快速色彩图像。",
    ["frame-fraction must be > 0 and <= 1."]="局部画幅比例必须大于 0 且不超过 1。",
    ["Grain coordinates must be nonnegative."]="颗粒坐标不能为负数。",
    ["The engine returned an invalid RGB image."]="引擎返回了无效的 RGB 图像。",
    ["Invalid worker command."]="渲染命令无效。",
}

local english = {
    ["请输入可读取的 PNG 水印文件路径。"]="Enter the path to a readable PNG watermark.",
    ["图片水印需要 PNG 文件。"]="Choose a PNG file for the image watermark.",
    ["输出文件不能覆盖水印图片。"]="Choose an output path different from the watermark image.",
}

local patterns = {
    {"^Output exists: (.+)$", "输出文件已存在：%s"},
    {"^The output already exists: (.+)$", "输出文件已存在：%s"},
    {"^Unsupported embedded input ICC profile: (.+)$", "不支持输入图像嵌入的 ICC 配置：%s"},
    {"^(.+) outside allowed range %[(.+), (.+)%]$", "%s 超出允许范围 [%s, %s]"},
    {"^(.+) must be a number from (.+) to (.+)%.$", "%s 必须是 %s 至 %s 之间的数值。"},
    {"^Unknown or invalid (.+) settings%.$", "未知或无效的 %s 设置。"},
    {"^(.+) requires true or false%.$", "%s 需要布尔值 true 或 false。"},
}

local Errors = {}
function Errors.text(detail)
    if Language.code() == "en" then
        local face = detail:match("^所选字体不可用：(.*)，请重新选择字体。$")
        if face then return string.format("The font %s is unavailable. Choose another font.", face) end
        return english[detail] or detail
    end
    if messages[detail] then return messages[detail] end
    for _, pair in ipairs(patterns) do
        local fields = {detail:match(pair[1])}
        if fields[1] then return string.format(pair[2], unpack(fields)) end
    end
    return detail
end
return Errors
