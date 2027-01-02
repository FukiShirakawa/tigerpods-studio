import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import 'state/studio_controller.dart';
import 'ui/tabs/home_controls_tab.dart';
import 'ui/tabs/nvkey_lab_tab.dart';
import 'ui/tabs/ota_firmware_tab.dart';
import 'ui/tabs/peq_studio_tab.dart';
import 'ui/widgets/liquid_glass.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const FlyccProApp());
}

class FlyccProApp extends StatefulWidget {
  const FlyccProApp({super.key});

  @override
  State<FlyccProApp> createState() => _FlyccProAppState();
}

class _FlyccProAppState extends State<FlyccProApp> with WidgetsBindingObserver {
  final StudioController _controller = StudioController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 退出或切到后台时，若存在未点击“永久写入双耳 DSP”的试听 PEQ，自动恢复为修改前 EQ
    if (state == AppLifecycleState.paused || state == AppLifecycleState.detached) {
      _controller.revertUncommittedEqOnExit();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.revertUncommittedEqOnExit();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lightScheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF007AFF),
      brightness: Brightness.light,
      surface: const Color(0xFFF2F2F7),
    );

    return MaterialApp(
      title: 'Flycc Professional Version',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        colorScheme: lightScheme,
        scaffoldBackgroundColor: const Color(0xFFF2F2F7),
        // 双端统一细腻的点击水波纹与按压高亮
        splashColor: const Color(0xFF007AFF).withValues(alpha: 0.12),
        highlightColor: Colors.white.withValues(alpha: 0.35),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          foregroundColor: Color(0xFF1C1C1E),
          elevation: 0,
        ),
        dividerColor: const Color(0xFFE5E5EA),
        switchTheme: SwitchThemeData(
          trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
          thumbColor: WidgetStateProperty.all(Colors.white),
          trackColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return const Color(0xFF34C759);
            }
            return const Color(0xFFE9E9EA);
          }),
        ),
        sliderTheme: const SliderThemeData(
          activeTrackColor: Color(0xFF007AFF),
          inactiveTrackColor: Color(0xFFE5E5EA),
          thumbColor: Colors.white,
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFF007AFF),
            foregroundColor: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: const Color(0xFF007AFF),
            side: const BorderSide(color: Color(0xFFD1D1D6)),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
      ),
      home: StudioShellScreen(controller: _controller),
    );
  }
}

class StudioShellScreen extends StatefulWidget {
  final StudioController controller;

  const StudioShellScreen({super.key, required this.controller});

  @override
  State<StudioShellScreen> createState() => _StudioShellScreenState();
}

class _StudioShellScreenState extends State<StudioShellScreen> {
  int _tabIndex = 0;

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;

    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final info = ctrl.deviceInfo;

        return Scaffold(
          backgroundColor: const Color(0xFFF2F2F7),
          extendBody: true,
          appBar: PreferredSize(
            preferredSize: const Size.fromHeight(62),
            child: ClipRect(
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                child: AppBar(
                  backgroundColor: Colors.white.withValues(alpha: 0.78),
                  titleSpacing: 16,
                  bottom: PreferredSize(
                    preferredSize: const Size.fromHeight(0.5),
                    child: Container(
                      height: 0.5,
                      color: const Color(0xFF000000).withValues(alpha: 0.08),
                    ),
                  ),
                  title: Row(
                    children: [
                      // 标记 3：替换为图四透明底黑色品牌图标，适配白色背景
                      Container(
                        width: 36,
                        height: 36,
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(
                            color: const Color(0xFF000000).withValues(alpha: 0.08),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.06),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Image.asset(
                          'assets/icons/icon_brand_tiger.png',
                          fit: BoxFit.contain,
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            // 标记 4：软件名称改为 Flycc Professional Version
                            Text(
                              'Flycc Professional Version',
                              style: TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF1C1C1E),
                                letterSpacing: -0.2,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              '自定义 PEQ · 自制 OTA',
                              style: TextStyle(
                                fontSize: 10.5,
                                color: Color(0xFF8E8E93),
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  actions: [
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 200),
                      child: (ctrl.isConnected && _tabIndex == 0 && ctrl.hasPendingControls)
                          ? Padding(
                              key: const ValueKey('confirm_btn'),
                              padding: const EdgeInsets.only(right: 8),
                              child: FilledButton(
                                onPressed: ctrl.commitPendingControls,
                                style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFF007AFF),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                  minimumSize: const Size(0, 30),
                                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                ),
                                child: const Text(
                                  '确定',
                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                                ),
                              ),
                            )
                          : const SizedBox.shrink(key: ValueKey('confirm_empty')),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(right: 14),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: ctrl.isConnected
                              ? const Color(0xFF34C759).withValues(alpha: 0.14)
                              : const Color(0xFF767680).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: ctrl.isConnected
                                ? const Color(0xFF34C759).withValues(alpha: 0.45)
                                : const Color(0xFF000000).withValues(alpha: 0.06),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.circle,
                              size: 8,
                              color: ctrl.isConnected
                                  ? const Color(0xFF34C759)
                                  : const Color(0xFF8E8E93),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              ctrl.isConnected ? '已连接' : '未连接',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: ctrl.isConnected
                                    ? const Color(0xFF1D8348)
                                    : const Color(0xFF6C6C70),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          body: Column(
            children: [
              // 顶部通知横幅：2 秒自动消失 + 液态玻璃淡入淡出动画
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 240),
                transitionBuilder: (child, animation) {
                  return FadeTransition(
                    opacity: animation,
                    child: SizeTransition(
                      sizeFactor: animation,
                      axisAlignment: -1.0,
                      child: child,
                    ),
                  );
                },
                child: ctrl.statusBanner == null
                    ? const SizedBox.shrink(key: ValueKey('banner_empty'))
                    : Padding(
                        key: ValueKey(ctrl.statusBanner),
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: BackdropFilter(
                            filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
                              decoration: BoxDecoration(
                                color: (ctrl.statusIsError
                                        ? const Color(0xFFFF3B30)
                                        : const Color(0xFF007AFF))
                                    .withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: (ctrl.statusIsError
                                          ? const Color(0xFFFF3B30)
                                          : const Color(0xFF007AFF))
                                      .withValues(alpha: 0.32),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    ctrl.statusIsError
                                        ? Icons.error_outline_rounded
                                        : Icons.check_circle_outline_rounded,
                                    size: 18,
                                    color: ctrl.statusIsError
                                        ? const Color(0xFFFF3B30)
                                        : const Color(0xFF007AFF),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      ctrl.statusBanner!,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w500,
                                        color: Color(0xFF1C1C1E),
                                      ),
                                    ),
                                  ),
                                  InkWell(
                                    onTap: ctrl.clearBanner,
                                    child: const Icon(
                                      Icons.close_rounded,
                                      size: 17,
                                      color: Color(0xFF6C6C70),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
              ),
              Expanded(
                child: IndexedStack(
                  index: _tabIndex,
                  children: [
                    HomeControlsTab(ctrl: ctrl),
                    PeqStudioTab(ctrl: ctrl),
                    OtaFirmwareTab(ctrl: ctrl),
                    NvkeyLabTab(ctrl: ctrl),
                  ],
                ),
              ),
            ],
          ),
          // iOS 26 / LSPosed 跨平台虹彩液态玻璃折射 Dock（Android & iOS 均原生支持）
          bottomNavigationBar: LiquidGlassDock(
            selectedIndex: _tabIndex,
            onSelected: (idx) => setState(() => _tabIndex = idx),
            items: const [
              LiquidDockItem(
                icon: Icons.headphones_outlined,
                selectedIcon: Icons.headphones_rounded,
                label: '耳机控制',
              ),
              LiquidDockItem(
                icon: Icons.equalizer_outlined,
                selectedIcon: Icons.equalizer_rounded,
                label: '10段 PEQ',
              ),
              LiquidDockItem(
                icon: Icons.system_update_alt_outlined,
                selectedIcon: Icons.system_update_alt_rounded,
                label: '自制 OTA',
              ),
              LiquidDockItem(
                icon: Icons.memory_outlined,
                selectedIcon: Icons.memory_rounded,
                label: '底层实验室',
              ),
            ],
          ),
        );
      },
    );
  }
}