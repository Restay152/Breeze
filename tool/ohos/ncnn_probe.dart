import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ncnn_ohos/ncnn_ohos.dart';

/// ncnn C API + waifu2x 鸿蒙调试探针。
///
/// 验证 `libncnn.so` 能通过 Dart FFI 加载，并用打包的 waifu2x upconv 2x 模型
/// 对 128/256/320 的输入图做 2x 超分。参考图取自内置 675×675 封面，
/// 输入由参考图 2x 降采样得到，因此可同时看全图、中心 1:1 细节和 PSNR。
/// CPU / Vulkan 可切换；日志同时写到
/// `/data/storage/el2/base/files/ncnn_probe.log`，Vulkan 原生崩溃后重启仍能看到。
///
/// 构建（真机 Vulkan 用 arm64 + Vulkan 版 libncnn.so）：
/// ```bash
/// dart ./script/build/build_ohos.dart --hap --arch arm64 --no-rust \
///   --no-impeller --entry tool/ohos/ncnn_probe.dart
/// ```
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const NcnnProbeApp());
}

class NcnnProbeApp extends StatelessWidget {
  const NcnnProbeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: Colors.green, useMaterial3: true),
      home: const NcnnProbePage(),
    );
  }
}

class NcnnProbePage extends StatefulWidget {
  const NcnnProbePage({super.key});

  @override
  State<NcnnProbePage> createState() => _NcnnProbePageState();
}

class _NcnnProbePageState extends State<NcnnProbePage> {
  static const List<int> _sizes = <int>[128, 256, 320];
  static const String _sampleAsset = 'asset/image/assets/default_cover.png';
  static const int _padding = 7;
  static const int _detailCrop = 240;
  static const String _logPath =
      '/data/storage/el2/base/files/ncnn_probe.log';

  final List<String> _lines = <String>[];
  String _previousLog = '';
  bool _running = false;
  bool _passed = false;
  bool _useVulkan = false;
  int _size = 256;
  double? _psnrNearest;
  double? _psnrWaifu2x;
  ui.Image? _original;
  ui.Image? _inputPreview;
  ui.Image? _output;
  ui.Image? _detail;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    await _loadPreviousLog();
    if (mounted) await _run();
  }

  Future<void> _loadPreviousLog() async {
    try {
      final file = File(_logPath);
      if (!await file.exists()) return;
      final text = await file.readAsString();
      if (text.trim().isEmpty) return;
      final lines = text.trimRight().split('\n');
      final tail = lines.length > 160
          ? lines.sublist(lines.length - 160)
          : lines;
      if (mounted) setState(() => _previousLog = tail.join('\n'));
    } catch (_) {
      // 读取失败不影响本次运行。
    }
  }

  void _log(String line) {
    // ignore: avoid_print
    print('[ncnn_probe] $line');
    try {
      File(_logPath).writeAsStringSync(
        '$line\n',
        mode: FileMode.append,
        flush: true,
      );
    } catch (_) {
      // 沙箱不可写时只保留屏幕日志。
    }
    if (!mounted) return;
    setState(() => _lines.add(line));
  }

  Future<void> _copyLogs() async {
    final buffer = StringBuffer();
    if (_previousLog.isNotEmpty) {
      buffer.writeln('===== 上次运行日志 =====');
      buffer.writeln(_previousLog);
      buffer.writeln();
    }
    buffer.writeln('===== 本次运行日志 (${_useVulkan ? 'Vulkan' : 'CPU'} ${_size}px) =====');
    buffer.write(_lines.join('\n'));
    try {
      await Clipboard.setData(ClipboardData(text: buffer.toString()));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('日志已复制')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('复制失败: $error')),
      );
    }
  }

  void _setMode(bool value) {
    if (_useVulkan == value) return;
    setState(() => _useVulkan = value);
    _run();
  }

  void _setSize(int value) {
    if (_size == value) return;
    setState(() => _size = value);
    _run();
  }

  Future<void> _run() async {
    if (_running) return;
    final mode = _useVulkan ? 'vulkan' : 'cpu';
    final size = _size;
    final refSize = size * 2;
    try {
      File(_logPath).writeAsStringSync(
        '\n===== ${DateTime.now().toIso8601String()} '
        'mode=$mode size=$size =====\n',
        mode: FileMode.append,
        flush: true,
      );
    } catch (_) {
      // 忽略日志文件写入失败。
    }
    setState(() {
      _running = true;
      _passed = false;
      _lines.clear();
      _psnrNearest = null;
      _psnrWaifu2x = null;
    });

    try {
      _log('mode=$mode size=$size');
      _log('platform=${Platform.operatingSystem}');
      _log('abi=${Abi.current()}');
      final ncnn = Ncnn.open();
      _log('libncnn.so loaded: version=${ncnn.version}');
      if (_useVulkan) {
        _log('ncnn gpu count = ${ncnn.gpuCount}');
      }

      final relu = ncnn.runRelu(<double>[-1, 2, -3, 4]);
      _log('ReLU([-1, 2, -3, 4]) = $relu');

      final param = (await rootBundle.load(
        'asset/waifu2x/noise0_scale2.0x_model.param',
      )).buffer.asUint8List();
      final model = (await rootBundle.load(
        'asset/waifu2x/noise0_scale2.0x_model.bin',
      )).buffer.asUint8List();
      _log('waifu2x model loaded: ${model.length} bytes');

      final sample = (await rootBundle.load(
        _sampleAsset,
      )).buffer.asUint8List();
      final codec = await ui.instantiateImageCodec(sample);
      final frame = await codec.getNextFrame();
      final source = frame.image;
      final sourceW = source.width;
      final sourceH = source.height;
      final raw = await source.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (raw == null) throw StateError('sample decode failed');
      if (sourceW < refSize || sourceH < refSize) {
        throw StateError('sample too small: ${sourceW}x$sourceH < $refSize');
      }

      final referenceRgb = _cropRgb(raw, sourceW, sourceH, refSize);
      source.dispose();
      codec.dispose();
      _log('sample: $_sampleAsset ${sourceW}x$sourceH -> ${refSize}x$refSize');

      final lo = _downscale2(referenceRgb, refSize, refSize);
      // upconv_7 模型需要 7px 边界填充，否则 6 层 valid 卷积会把输入缩小，
      // 反卷积后不足 2x。
      final padded = _padReplicate(lo, size, size, _padding);
      _log(
        'input: $size x $size, padded +$_padding -> '
        '${size + _padding * 2} x ${size + _padding * 2}',
      );

      final result = ncnn.waifu2x(
        param: param,
        model: model,
        rgb: padded,
        width: size + _padding * 2,
        height: size + _padding * 2,
        threads: 4,
        useVulkan: _useVulkan,
      );
      _log(
        'waifu2x: ${result.inputWidth}x${result.inputHeight} -> '
        '${result.width}x${result.height}, '
        '${result.elapsed.inMilliseconds} ms',
      );
      _log('ncnn actual use_vulkan_compute = ${result.vulkanActive}');
      if (_useVulkan && !result.vulkanActive) {
        throw StateError('Vulkan 已选择，但 ncnn 实际回退到 CPU');
      }

      final nearest = _nearest2x(lo, size, size);
      final diff = _meanAbsDiff(result.rgb, nearest);
      final range = _range(result.rgb);
      final nearestPsnr = _psnr(nearest, referenceRgb);
      final waifu2xPsnr = _psnr(result.rgb, referenceRgb);
      _log('mean |waifu2x - nearest| = ${diff.toStringAsFixed(2)}');
      _log('output range = ${range.$1}..${range.$2}');
      _log(
        'PSNR nearest = ${_fmtDb(nearestPsnr)}, '
        'waifu2x = ${_fmtDb(waifu2xPsnr)}',
      );
      final gain = waifu2xPsnr - nearestPsnr;
      if (gain.isFinite) {
        _log(
          'PSNR gain = ${gain >= 0 ? '+' : ''}'
          '${gain.toStringAsFixed(2)} dB',
        );
      }

      final original = await _decodeRgba(
        _rgbToRgba(referenceRgb),
        refSize,
        refSize,
      );
      final inputPreview = await _decodeRgba(
        _rgbToRgba(nearest),
        refSize,
        refSize,
      );
      final output = await _decodeRgba(
        _rgbToRgba(result.rgb),
        result.width,
        result.height,
      );
      ui.Image? detail;
      if (result.width == refSize && result.height == refSize) {
        final detailData = _makeDetail(
          nearest,
          result.rgb,
          result.width,
          result.height,
        );
        detail = await _decodeRgba(
          _rgbToRgba(detailData.$1),
          detailData.$2,
          detailData.$3,
        );
      }

      try {
        await _savePng('waifu2x_original.png', original);
        await _savePng('waifu2x_input.png', inputPreview);
        await _savePng('waifu2x_output.png', output);
        if (detail != null) {
          await _savePng('waifu2x_detail.png', detail);
        }
        _log('saved PNG to /data/storage/el2/base/files');
      } catch (error) {
        _log('save PNG failed: $error');
      }

      final passed =
          result.width == refSize &&
          result.height == refSize &&
          diff > 1.0 &&
          range.$1 >= 0 &&
          range.$2 <= 255;
      _log(passed ? 'PASS' : 'FAIL');

      if (!mounted) {
        original.dispose();
        inputPreview.dispose();
        output.dispose();
        detail?.dispose();
        return;
      }
      setState(() {
        _original?.dispose();
        _inputPreview?.dispose();
        _output?.dispose();
        _detail?.dispose();
        _original = original;
        _inputPreview = inputPreview;
        _output = output;
        _detail = detail;
        _passed = passed;
        _psnrNearest = nearestPsnr;
        _psnrWaifu2x = waifu2xPsnr;
      });
    } catch (error, stackTrace) {
      _log('ERROR: $error');
      _log('$stackTrace');
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  static Future<void> _savePng(String name, ui.Image image) async {
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    if (png == null) return;
    // 应用内可见的沙箱路径；物理路径是
    // /data/app/el2/100/base/com.zephyr.breeze.ohos/files。
    final dir = Directory('/data/storage/el2/base/files');
    await dir.create(recursive: true);
    await File('${dir.path}/$name').writeAsBytes(
      png.buffer.asUint8List(),
    );
  }

  static Uint8List _cropRgb(ByteData raw, int w, int h, int size) {
    if (w < size || h < size) {
      throw StateError('source image too small: ${w}x$h');
    }
    final bytes = raw.buffer.asUint8List(raw.offsetInBytes, raw.lengthInBytes);
    final ox = (w - size) ~/ 2;
    final oy = (h - size) ~/ 2;
    final out = Uint8List(size * size * 3);
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        final s = ((oy + y) * w + ox + x) * 4;
        final d = (y * size + x) * 3;
        out[d] = bytes[s];
        out[d + 1] = bytes[s + 1];
        out[d + 2] = bytes[s + 2];
      }
    }
    return out;
  }

  static Uint8List _padReplicate(
    Uint8List rgb,
    int w,
    int h,
    int padding,
  ) {
    final outW = w + padding * 2;
    final outH = h + padding * 2;
    final out = Uint8List(outW * outH * 3);
    for (var y = 0; y < outH; y++) {
      final sy = (y - padding).clamp(0, h - 1);
      for (var x = 0; x < outW; x++) {
        final sx = (x - padding).clamp(0, w - 1);
        final s = (sy * w + sx) * 3;
        final d = (y * outW + x) * 3;
        out[d] = rgb[s];
        out[d + 1] = rgb[s + 1];
        out[d + 2] = rgb[s + 2];
      }
    }
    return out;
  }

  static Uint8List _downscale2(Uint8List rgb, int w, int h) {
    final outW = w ~/ 2;
    final outH = h ~/ 2;
    final out = Uint8List(outW * outH * 3);
    for (var y = 0; y < outH; y++) {
      for (var x = 0; x < outW; x++) {
        for (var c = 0; c < 3; c++) {
          final x0 = x * 2;
          final y0 = y * 2;
          final sum =
              rgb[((y0) * w + x0) * 3 + c] +
              rgb[((y0) * w + x0 + 1) * 3 + c] +
              rgb[((y0 + 1) * w + x0) * 3 + c] +
              rgb[((y0 + 1) * w + x0 + 1) * 3 + c];
          out[(y * outW + x) * 3 + c] = (sum + 2) ~/ 4;
        }
      }
    }
    return out;
  }

  static Uint8List _nearest2x(Uint8List rgb, int w, int h) {
    final outW = w * 2;
    final outH = h * 2;
    final out = Uint8List(outW * outH * 3);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        for (var c = 0; c < 3; c++) {
          final v = rgb[(y * w + x) * 3 + c];
          final x0 = x * 2;
          final y0 = y * 2;
          out[((y0) * outW + x0) * 3 + c] = v;
          out[((y0) * outW + x0 + 1) * 3 + c] = v;
          out[((y0 + 1) * outW + x0) * 3 + c] = v;
          out[((y0 + 1) * outW + x0 + 1) * 3 + c] = v;
        }
      }
    }
    return out;
  }

  static Uint8List _rgbToRgba(Uint8List rgb) {
    final out = Uint8List(rgb.length ~/ 3 * 4);
    for (var i = 0, j = 0; i < rgb.length; i += 3, j += 4) {
      out[j] = rgb[i];
      out[j + 1] = rgb[i + 1];
      out[j + 2] = rgb[i + 2];
      out[j + 3] = 255;
    }
    return out;
  }

  static double _meanAbsDiff(Uint8List a, Uint8List b) {
    if (a.length != b.length) return double.infinity;
    var sum = 0;
    for (var i = 0; i < a.length; i++) {
      sum += (a[i] - b[i]).abs();
    }
    return sum / a.length;
  }

  static double _psnr(Uint8List a, Uint8List b) {
    if (a.length != b.length || a.isEmpty) return double.nan;
    var mse = 0.0;
    for (var i = 0; i < a.length; i++) {
      final d = a[i] - b[i];
      mse += d * d;
    }
    mse /= a.length;
    if (mse <= 1e-12) return 99.0;
    return 10 * math.log(255 * 255 / mse) / math.ln10;
  }

  /// 中心 1:1 细节：左最近邻、右 waifu2x，中间 2px 分隔条。
  static (Uint8List, int, int) _makeDetail(
    Uint8List nearest,
    Uint8List output,
    int width,
    int height,
  ) {
    final crop = math.min(_detailCrop, math.min(width, height));
    final outW = crop * 2 + 2;
    final out = Uint8List(outW * crop * 3);
    final ox = (width - crop) ~/ 2;
    final oy = (height - crop) ~/ 2;
    for (var y = 0; y < crop; y++) {
      for (var x = 0; x < crop; x++) {
        final s = ((oy + y) * width + ox + x) * 3;
        final d = (y * outW + x) * 3;
        out[d] = nearest[s];
        out[d + 1] = nearest[s + 1];
        out[d + 2] = nearest[s + 2];
        final d2 = (y * outW + crop + 2 + x) * 3;
        out[d2] = output[s];
        out[d2 + 1] = output[s + 1];
        out[d2 + 2] = output[s + 2];
      }
      for (var x = crop; x < crop + 2; x++) {
        final d = (y * outW + x) * 3;
        out[d] = 96;
        out[d + 1] = 96;
        out[d + 2] = 96;
      }
    }
    return (out, outW, crop);
  }

  static String _fmtDb(double value) =>
      value.isFinite ? '${value.toStringAsFixed(2)} dB' : 'n/a';

  static (int, int) _range(Uint8List rgb) {
    var min = 255;
    var max = 0;
    for (final v in rgb) {
      if (v < min) min = v;
      if (v > max) max = v;
    }
    return (min, max);
  }

  static Future<ui.Image> _decodeRgba(
    Uint8List rgba,
    int width,
    int height,
  ) {
    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      rgba,
      width,
      height,
      ui.PixelFormat.rgba8888,
      completer.complete,
    );
    return completer.future;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final icon = _running
        ? const SizedBox(
            width: 64,
            height: 64,
            child: CircularProgressIndicator(strokeWidth: 6),
          )
        : Icon(
            _passed ? Icons.check_circle : Icons.error_outline,
            size: 64,
            color: _passed ? Colors.green : theme.colorScheme.error,
          );

    return Scaffold(
      appBar: AppBar(
        title: const Text('ncnn · waifu2x OHOS 调试'),
        actions: [
          IconButton(
            tooltip: '复制日志',
            onPressed: _copyLogs,
            icon: const Icon(Icons.copy),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          Center(child: icon),
          const SizedBox(height: 8),
          Center(
            child: Text(
              _running ? 'Running…' : (_passed ? 'PASS' : 'FAIL'),
              style: theme.textTheme.headlineSmall,
            ),
          ),
          const SizedBox(height: 12),
          Center(
            child: Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('CPU'),
                  selected: !_useVulkan,
                  onSelected: _running ? null : (_) => _setMode(false),
                ),
                ChoiceChip(
                  label: const Text('Vulkan'),
                  selected: _useVulkan,
                  onSelected: _running ? null : (_) => _setMode(true),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Center(
            child: Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text('输入尺寸', style: TextStyle(fontSize: 12)),
                for (final size in _sizes)
                  ChoiceChip(
                    label: Text('$size'),
                    selected: _size == size,
                    onSelected: _running ? null : (_) => _setSize(size),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _preview('参考 ${_size * 2}px', _original),
              _preview('输入 $_size→${_size * 2}', _inputPreview),
              _preview('waifu2x ${_size * 2}px', _output),
            ],
          ),
          if (_psnrNearest != null && _psnrWaifu2x != null) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              color: Colors.black12,
              child: Row(
                children: [
                  Text('PSNR', style: theme.textTheme.labelLarge),
                  const Spacer(),
                  Text(
                    '最近邻 ${_fmtDb(_psnrNearest!)}  →  '
                    'waifu2x ${_fmtDb(_psnrWaifu2x!)}',
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
          if (_detail != null) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                Text('细节对比 1:1', style: theme.textTheme.titleMedium),
                const Spacer(),
                Text('中心裁剪', style: theme.textTheme.labelSmall),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Container(
                color: Colors.black12,
                child: InteractiveViewer(
                  maxScale: 4,
                  child: AspectRatio(
                    aspectRatio: _detail!.width / _detail!.height,
                    child: RawImage(
                      image: _detail,
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.none,
                    ),
                  ),
                ),
              ),
            ),
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                '左：最近邻输入  |  右：waifu2x 2x',
                style: TextStyle(fontSize: 11),
              ),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Text('运行日志', style: theme.textTheme.titleMedium),
              const Spacer(),
              TextButton.icon(
                onPressed: _copyLogs,
                icon: const Icon(Icons.copy, size: 18),
                label: const Text('复制'),
              ),
            ],
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            color: Colors.black12,
            child: SelectableText(
              _lines.isEmpty ? '（暂无日志）' : _lines.join('\n'),
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            ),
          ),
          if (_previousLog.isNotEmpty)
            ExpansionTile(
              initiallyExpanded: true,
              tilePadding: EdgeInsets.zero,
              title: const Text('上次运行日志（崩溃后仍保留）'),
              childrenPadding: const EdgeInsets.only(bottom: 8),
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  color: Colors.black12,
                  child: SelectableText(
                    _previousLog,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                    ),
                  ),
                ),
              ],
            ),
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'Vulkan 在模拟器/无可用驱动的设备上可能直接原生崩溃；'
              '日志已实时写入 ncnn_probe.log，重启后可在上方查看并复制。',
              style: TextStyle(fontSize: 11),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _running ? null : _run,
        child: const Icon(Icons.refresh),
      ),
    );
  }

  Widget _preview(String label, ui.Image? image) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Column(
          children: [
            Text(
              label,
              style: const TextStyle(fontSize: 10),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            AspectRatio(
              aspectRatio: 1,
              child: Container(
                color: Colors.black12,
                child: image == null
                    ? const SizedBox.shrink()
                    : RawImage(image: image, fit: BoxFit.contain),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
