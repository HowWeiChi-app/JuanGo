// 拍照掃描用的相機：按快門就回傳照片，沒有預覽、濾鏡那些步驟（取代 Google 的文件掃描畫面）。
import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'dev_log.dart';
import 'sf_icons.dart';
import 'theme.dart';
import 'widgets.dart';

/// 拍一張照片，回傳檔案路徑；取消回傳 null
Future<String?> takePhoto(BuildContext c) =>
    presentFull<String>(c, const CameraPage());

class CameraPage extends StatefulWidget {
  const CameraPage({super.key, this.cameras = availableCameras});

  /// 測試時換成假的
  final Future<List<CameraDescription>> Function() cameras;

  @override
  State<CameraPage> createState() => _CameraPageState();
}

class _CameraPageState extends State<CameraPage> with WidgetsBindingObserver {
  CameraController? _camera;
  String? _problem;
  bool _torch = false, _busy = false, _opening = false;
  Offset? _focus;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_open());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_camera?.dispose());
    super.dispose();
  }

  // 離開 App 要放掉相機，別的 App 才能用；回來再打開。
  // 詢問權限的視窗也會讓 App 短暫變成 inactive，這時還沒有相機，不會重開
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && _camera != null) {
      final old = _camera;
      setState(() {
        _camera = null;
        _torch = false;
      });
      unawaited(old?.dispose());
    } else if (state == AppLifecycleState.resumed && _camera == null) {
      unawaited(_open());
    }
  }

  Future<void> _open() async {
    if (_opening) return;
    _opening = true;
    CameraController? camera;
    try {
      // 系統的相機服務偶爾會卡住不回應，不要讓畫面一直空白
      final all = await widget.cameras().timeout(const Duration(seconds: 8));
      if (all.isEmpty) throw CameraException('NoCamera', null);
      camera = CameraController(
        all.firstWhere(
          (c) => c.lensDirection == CameraLensDirection.back,
          orElse: () => all.first,
        ),
        ResolutionPreset.max,
        enableAudio: false,
      );
      await camera.initialize();
      await camera.lockCaptureOrientation(DeviceOrientation.portraitUp);
      if (!mounted) return unawaited(camera.dispose());
      setState(() {
        _camera = camera;
        _problem = null;
      });
    } catch (e) {
      unawaited(camera?.dispose());
      DevLog.add('scan', '相機打不開：$e');
      if (!mounted) return;
      final denied = e is CameraException && e.code.contains('AccessDenied');
      setState(
        () => _problem = denied
            ? '未允許使用相機，請至系統「設定 › 應用程式 › 捲字 › 權限」開啟。'
            : '無法開啟相機，請重新啟動手機後再試一次，或改用「從相簿選取照片」。',
      );
    } finally {
      _opening = false;
    }
  }

  Future<void> _shoot() async {
    final camera = _camera;
    if (camera == null || _busy) return;
    setState(() => _busy = true);
    try {
      final photo = await camera.takePicture();
      if (mounted) Navigator.of(context).pop(photo.path);
    } catch (e) {
      DevLog.add('scan', '拍照失敗：$e');
      if (!mounted) return;
      setState(() => _busy = false);
      unawaited(showAlert(context, '拍照失敗，請再試一次'));
    }
  }

  Future<void> _toggleTorch() async {
    try {
      await _camera?.setFlashMode(_torch ? FlashMode.off : FlashMode.torch);
      if (mounted) setState(() => _torch = !_torch);
    } catch (_) {
      // 這台沒有閃光燈
    }
  }

  Future<void> _focusAt(Offset at, Size size) async {
    final point = Offset(
      (at.dx / size.width).clamp(0, 1),
      (at.dy / size.height).clamp(0, 1),
    );
    setState(() => _focus = at);
    try {
      await _camera?.setFocusPoint(point);
      await _camera?.setExposurePoint(point);
    } catch (_) {
      // 不支援指定對焦的鏡頭：維持自動
    }
    await Future<void>.delayed(const Duration(milliseconds: 700));
    if (mounted && _focus == at) setState(() => _focus = null);
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final camera = _camera;
    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                CircleBtn(
                  icon: SFIcons.xmark,
                  label: '關閉',
                  onTap: () => Navigator.of(context).pop(),
                ),
                Text(
                  '拍照掃描',
                  style: ts(F.headline, w: w6, c: p.ink),
                ),
                CircleBtn(
                  icon: _torch ? SFIcons.boltFill : SFIcons.bolt,
                  label: _torch ? '關閉補光' : '開啟補光',
                  onTap: camera == null ? null : _toggleTorch,
                ),
              ],
            ),
          ),
          Expanded(
            child: Center(
              child: _problem != null
                  ? Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        _problem!,
                        textAlign: TextAlign.center,
                        style: ts(F.body, c: p.sec),
                      ),
                    )
                  : camera == null
                  ? Text('正在開啟相機…', style: ts(F.body, c: p.sec))
                  : ClipRRect(
                      borderRadius: BorderRadius.circular(Radii.section),
                      child: CameraPreview(
                        camera,
                        child: LayoutBuilder(
                          builder: (_, box) => GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTapUp: (d) =>
                                _focusAt(d.localPosition, box.biggest),
                            child: Stack(
                              children: [
                                if (_focus case final f?)
                                  Positioned(
                                    left: f.dx - 32,
                                    top: f.dy - 32,
                                    child: Container(
                                      width: 64,
                                      height: 64,
                                      decoration: BoxDecoration(
                                        border: Border.all(
                                          color: p.accent,
                                          width: 2,
                                        ),
                                        borderRadius: BorderRadius.circular(
                                          Radii.md,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: CircleBtn(
              icon: SFIcons.camera,
              label: '拍照',
              size: 72,
              fill: p.accent,
              color: p.onAccent,
              onTap: camera == null || _busy ? null : _shoot,
            ),
          ),
        ],
      ),
    );
  }
}
