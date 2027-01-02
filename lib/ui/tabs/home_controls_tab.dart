import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../../protocol/yfy_controller.dart';
import '../../state/studio_controller.dart';
import '../widgets/liquid_glass.dart';

class HomeControlsTab extends StatelessWidget {
  final StudioController ctrl;

  const HomeControlsTab({super.key, required this.ctrl});

  @override
  Widget build(BuildContext context) {
    if (!ctrl.isConnected) {
      return _DisconnectedLanding(ctrl: ctrl);
    }

    final info = ctrl.deviceInfo!;
    final s = ctrl.settings!;
    final bat = info.battery;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
      children: [
        // Hero Earbud Identity & Battery Card
        _GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF007AFF), Color(0xFF5856D6)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF007AFF).withValues(alpha: 0.28),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Image.asset(
                      'assets/icons/icon_connect_logo.png',
                      width: 24,
                      height: 24,
                      fit: BoxFit.contain,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: double.infinity,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              info.bluetoothName ?? info.modelDisplayName,
                              maxLines: 1,
                              softWrap: false,
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF1C1C1E),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${info.projectCode != null ? "板型 ${info.projectCode} · " : ""}固件 ${info.firmwareVersion ?? "未知"} · ${ctrl.race?.transport.kind.toUpperCase()}',
                          style: const TextStyle(fontSize: 12, color: Color(0xFF8E8E93)),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: '刷新状态',
                    onPressed: ctrl.refreshDeviceState,
                    icon: const Icon(Icons.refresh_rounded, color: Color(0xFF6C6C70)),
                  ),
                  IconButton(
                    tooltip: '断开连接',
                    onPressed: () => ctrl.disconnect(),
                    icon: const Icon(Icons.link_off_rounded, color: Color(0xFFFF3B30)),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _BatteryTile(
                      label: '左耳 L${info.agentSide == "left" ? " · 主" : ""}',
                      percent: bat.left,
                      charging: bat.leftCharging,
                      icon: Icons.earbuds_rounded,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _BatteryTile(
                      label: '右耳 R${info.agentSide == "right" ? " · 主" : ""}',
                      percent: bat.right,
                      charging: bat.rightCharging,
                      icon: Icons.earbuds_rounded,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _BatteryTile(
                      label: '充电仓',
                      percent: bat.caseBox,
                      charging: bat.caseCharging,
                      icon: Icons.battery_charging_full_rounded,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Noise Control & FlyCC ANC Scenes
        _GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _SectionHeader(icon: Icons.noise_control_off_rounded, title: '噪声控制与降噪场景'),
              const SizedBox(height: 12),
              Row(
                children: [
                  _AncModeButton(
                    label: '降噪',
                    icon: Icons.hearing_disabled_rounded,
                    selected: s.ancMode == AncMode.anc,
                    onTap: () => ctrl.setAncMode(AncMode.anc),
                  ),
                  const SizedBox(width: 8),
                  _AncModeButton(
                    label: '自适应',
                    icon: Icons.auto_awesome_rounded,
                    selected: s.ancMode == AncMode.adaptive,
                    onTap: () => ctrl.setAncMode(AncMode.adaptive),
                  ),
                  const SizedBox(width: 8),
                  _AncModeButton(
                    label: '关闭',
                    icon: Icons.block_rounded,
                    selected: s.ancMode == AncMode.off,
                    onTap: () => ctrl.setAncMode(AncMode.off),
                  ),
                  const SizedBox(width: 8),
                  _AncModeButton(
                    label: '通透',
                    icon: Icons.record_voice_over_rounded,
                    selected: s.ancMode == AncMode.transparency,
                    onTap: () => ctrl.setAncMode(AncMode.transparency),
                  ),
                ],
              ),
              if (s.ancMode == AncMode.anc) ...[
                const SizedBox(height: 14),
                const Text(
                  'FlyCC 降噪深度场景 (Setting 8)',
                  style: TextStyle(fontSize: 12, color: Color(0xFF8E8E93)),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: ancSceneLabels.entries.map((e) {
                    final active = s.ancScene == e.key;
                    return ChoiceChip(
                      label: Text(e.value),
                      selected: active,
                      selectedColor: const Color(0xFF007AFF).withValues(alpha: 0.14),
                      backgroundColor: const Color(0xFFF2F2F7),
                      labelStyle: TextStyle(
                        fontSize: 12.5,
                        fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                        color: active ? const Color(0xFF007AFF) : const Color(0xFF3A3A3C),
                      ),
                      side: BorderSide(
                        color: active
                            ? const Color(0xFF007AFF).withValues(alpha: 0.4)
                            : Colors.transparent,
                      ),
                      onSelected: (_) => ctrl.stageYfySetting(YfySettingId.ancFilter, e.key),
                    );
                  }).toList(),
                ),
              ],
              const Divider(height: 24, color: Color(0xFFE5E5EA)),
              if (ctrl.supportsConversationAwareness)
                LiquidGlassSwitchRow(
                  title: const Text('对话感知 (说话自动调低媒体并通透)'),
                  value: s.conversationAwareness,
                  onChanged: (v) => ctrl.stageYfySetting(YfySettingId.conversationAwareness, v ? 1 : 2),
                ),
              LiquidGlassSwitchRow(
                title: const Text(
                  '自适应动态环境降噪',
                  style: TextStyle(color: Color(0xFF1C1C1E), fontSize: 14.5),
                ),
                value: s.adaptiveAnc,
                onChanged: (v) => ctrl.stageYfySetting(YfySettingId.adaptiveAnc, v ? 1 : 0),
              ),
              LiquidGlassSwitchRow(
                title: const Text(
                  '人声通透增强 (Vivid Transparency)',
                  style: TextStyle(color: Color(0xFF1C1C1E), fontSize: 14.5),
                ),
                value: s.vividTransparency,
                onChanged: (v) => ctrl.stageYfySetting(YfySettingId.vividTransparency, v ? 1 : 0),
              ),
              LiquidGlassSwitchRow(
                title: const Text(
                  '抗风噪抑制 (户外骑行防风声)',
                  style: TextStyle(color: Color(0xFF1C1C1E), fontSize: 14.5),
                ),
                value: s.windNoiseReduction,
                onChanged: (v) => ctrl.stageYfySetting(YfySettingId.windNoise, v ? 1 : 0),
              ),
              if (s.windNoiseReduction)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(
                    children: [
                      const Text(
                        '风噪检测灵敏度',
                        style: TextStyle(fontSize: 13.5, color: Color(0xFF3A3A3C)),
                      ),
                      const Spacer(),
                      _LiquidGlassMenuButton<int>(
                        currentLabel: windSensitivityLabels[s.windSensitivity.clamp(0, 2)],
                        options: List.generate(
                          3,
                          (i) => _LiquidMenuOption(
                            value: i,
                            label: windSensitivityLabels[i],
                            icon: Icons.air_rounded,
                          ),
                        ),
                        selectedValue: s.windSensitivity.clamp(0, 2),
                        onSelected: (v) => ctrl.stageYfySetting(YfySettingId.windNoiseSensitivity, v),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 快捷切换已刷入的硬件 EQ 槽位
        _GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: _SectionHeader(icon: Icons.equalizer_rounded, title: '硬件 EQ 槽位快捷切换'),
                  ),
                  SizedBox(
                    width: 28,
                    height: 28,
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      tooltip: '重新读取耳机槽位',
                      onPressed: ctrl.isReadingHardwareSlots ? null : ctrl.refreshHardwareEqSlots,
                      icon: ctrl.isReadingHardwareSlots
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh_rounded, size: 17, color: Color(0xFF007AFF)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: List.generate(4, (i) {
                  final slot = i + 1;
                  final active = ctrl.targetFlashSlot == slot;
                  final label = ctrl.getSlotDisplayLabel(slot);
                  return Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(left: i == 0 ? 0 : 6),
                      child: LiquidPressEffect(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => ctrl.switchHardwareEqSlot(slot),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                          decoration: BoxDecoration(
                            color: active
                                ? const Color(0xFF007AFF)
                                : const Color(0xFFF2F2F7),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Column(
                            children: [
                              Text(
                                '槽$slot',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: active ? Colors.white : const Color(0xFF1C1C1E),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10,
                                  color: active
                                      ? Colors.white.withValues(alpha: 0.9)
                                      : const Color(0xFF8E8E93),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 空间音频（仅在已连接耳机芯片支持硬件陀螺仪时显示）
        if (ctrl.supportsSpatialAudio) ...[
          _GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _SectionHeader(icon: Icons.surround_sound_rounded, title: '空间音频'),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Text(
                      '空间音频',
                      style: TextStyle(fontSize: 14, color: Color(0xFF1C1C1E)),
                    ),
                    const Spacer(),
                    _LiquidGlassMenuButton<HeadTrackingMode>(
                      currentLabel: s.headTracking == HeadTrackingMode.headTracked
                          ? '头部追踪'
                          : s.headTracking == HeadTrackingMode.fixed
                              ? '固定'
                              : '关闭',
                      options: const [
                        _LiquidMenuOption(
                          value: HeadTrackingMode.off,
                          label: '关闭',
                          icon: Icons.block_rounded,
                        ),
                        _LiquidMenuOption(
                          value: HeadTrackingMode.fixed,
                          label: '固定',
                          icon: Icons.surround_sound_rounded,
                        ),
                        _LiquidMenuOption(
                          value: HeadTrackingMode.headTracked,
                          label: '头部追踪',
                          icon: Icons.track_changes_rounded,
                        ),
                      ],
                      selectedValue: s.headTracking,
                      onSelected: (mode) => ctrl.stageSpatialMode(mode),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => ctrl.stageYfySetting(
                          YfySettingId.gyroCalibrate,
                          1,
                        ),
                        icon: const Icon(Icons.compass_calibration_rounded, size: 17),
                        label: const Text('陀螺仪校准'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => ctrl.stageYfySetting(
                          YfySettingId.gyroSync,
                          1,
                        ),
                        icon: const Icon(Icons.sync_rounded, size: 17),
                        label: const Text('双耳追踪居中'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],

        // 独立卡片：一拖二与低延迟（修复开关动画 & 延迟提交）
        _GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _SectionHeader(icon: Icons.devices_rounded, title: ctrl.supportsEmpMultipoint ? '一拖二与低延迟' : '低延迟模式'),
              const SizedBox(height: 6),
              if (ctrl.supportsEmpMultipoint)
                LiquidGlassSwitchRow(
                  title: const Text(
                    '双设备一拖二无缝切换 (EMP Multipoint)',
                    style: TextStyle(color: Color(0xFF1C1C1E), fontSize: 14.5),
                  ),
                  subtitle: Text(
                    '切换策略: ${s.empMode == EmpSwitchMode.smart ? "智能音频优先" : "标准抢占"}',
                    style: const TextStyle(color: Color(0xFF8E8E93), fontSize: 12),
                  ),
                  value: s.empEnabled,
                  onChanged: (v) => ctrl.stageYfySetting(
                    YfySettingId.empMultipoint,
                    v ? 1 : 2,
                  ),
                ),
              LiquidGlassSwitchRow(
                title: const Text(
                  '游戏超低延迟模式 (Game Mode)',
                  style: TextStyle(color: Color(0xFF1C1C1E), fontSize: 14.5),
                ),
                subtitle: Text(
                  ctrl.a2dpGameMs != null
                      ? '当前硬件 A2DP 缓冲: 普通 ${ctrl.a2dpNormalMs}ms / 游戏 ${ctrl.a2dpGameMs}ms'
                      : '缩短蓝牙音频缓冲延迟，音画同步',
                  style: const TextStyle(color: Color(0xFF8E8E93), fontSize: 12),
                ),
                value: s.gameMode,
                onChanged: (v) => ctrl.stageYfySetting(
                  YfySettingId.gameMode,
                  v ? 1 : 0,
                ),
              ),
              if (ctrl.a2dpGameMs != null) _LatencyQuickTuner(ctrl: ctrl),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Stem Force / Tap Gestures & Sensitivity Calibration
        _GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _SectionHeader(icon: Icons.touch_app_rounded, title: '压感手势与入耳灵敏度校准'),
              const SizedBox(height: 8),
              _DropdownSettingRow(
                title: '左耳长按压感切换',
                value: s.pressL.clamp(0, pressSensorCycleLabels.length - 1),
                items: List.generate(
                  pressSensorCycleLabels.length,
                  (i) => DropdownMenuItem(value: i, child: Text(pressSensorCycleLabels[i])),
                ),
                onChanged: (v) => ctrl.stageYfySetting(YfySettingId.pressSensorL, v),
              ),
              _DropdownSettingRow(
                title: '右耳长按压感切换',
                value: s.pressR.clamp(0, pressSensorCycleLabels.length - 1),
                items: List.generate(
                  pressSensorCycleLabels.length,
                  (i) => DropdownMenuItem(value: i, child: Text(pressSensorCycleLabels[i])),
                ),
                onChanged: (v) => ctrl.stageYfySetting(YfySettingId.pressSensorR, v),
              ),
              _DropdownSettingRow(
                title: '左耳双击操作',
                value: tapActionLabels.containsKey(s.doubleTapL) ? s.doubleTapL : 1,
                items: tapActionLabels.entries
                    .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                    .toList(),
                onChanged: (v) => ctrl.stageYfySetting(YfySettingId.doubleTapL, v),
              ),
              _DropdownSettingRow(
                title: '右耳双击操作',
                value: tapActionLabels.containsKey(s.doubleTapR) ? s.doubleTapR : 1,
                items: tapActionLabels.entries
                    .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                    .toList(),
                onChanged: (v) => ctrl.stageYfySetting(YfySettingId.doubleTapR, v),
              ),
              _DropdownSettingRow(
                title: '左耳三击操作',
                value: tapActionLabels.containsKey(s.tripleTapL) ? s.tripleTapL : 2,
                items: tapActionLabels.entries
                    .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                    .toList(),
                onChanged: (v) => ctrl.stageYfySetting(YfySettingId.tripleTapL, v),
              ),
              _DropdownSettingRow(
                title: '右耳三击操作',
                value: tapActionLabels.containsKey(s.tripleTapR) ? s.tripleTapR : 3,
                items: tapActionLabels.entries
                    .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                    .toList(),
                onChanged: (v) => ctrl.stageYfySetting(YfySettingId.tripleTapR, v),
              ),
              const Divider(height: 22, color: Color(0xFFE5E5EA)),
              _CommitSliderRow(
                label: '左耳压感力度灵敏度',
                value: s.pressSensitivityL.toDouble(),
                unit: '%',
                onCommit: (v) => ctrl.stageYfySetting(YfySettingId.pressSensitivityL, v.round()),
              ),
              _CommitSliderRow(
                label: '右耳压感力度灵敏度',
                value: s.pressSensitivityR.toDouble(),
                unit: '%',
                onCommit: (v) => ctrl.stageYfySetting(YfySettingId.pressSensitivityR, v.round()),
              ),
              LiquidGlassSwitchRow(
                title: const Text(
                  '光学 / 电容入耳检测 (取下暂停，戴上播放)',
                  style: TextStyle(color: Color(0xFF1C1C1E), fontSize: 14.5),
                ),
                value: s.inEarDetection,
                onChanged: (v) => ctrl.stageYfySetting(YfySettingId.inEarDetection, v ? 1 : 0),
              ),
              if (s.inEarDetection) ...[
                _CommitSliderRow(
                  label: '左耳入耳感应阈值',
                  value: s.inEarSensitivityL.toDouble(),
                  unit: '%',
                  onCommit: (v) => ctrl.stageYfySetting(YfySettingId.inEarSensitivityL, v.round()),
                ),
                _CommitSliderRow(
                  label: '右耳入耳感应阈值',
                  value: s.inEarSensitivityR.toDouble(),
                  unit: '%',
                  onCommit: (v) => ctrl.stageYfySetting(YfySettingId.inEarSensitivityR, v.round()),
                ),
              ],
              LiquidGlassSwitchRow(
                title: const Text(
                  '防误触：仅佩戴入耳时响应柄部按压',
                  style: TextStyle(color: Color(0xFF1C1C1E), fontSize: 14.5),
                ),
                value: s.touchWhileWorn,
                onChanged: (v) => ctrl.stageYfySetting(YfySettingId.touchWhileWorn, v ? 1 : 0),
              ),
              if (ctrl.supportsHeadGestures)
                LiquidGlassSwitchRow(
                  title: const Text(
                    '头部动作接听/拒接来电 (点头接听，摇头挂断)',
                    style: TextStyle(color: Color(0xFF1C1C1E), fontSize: 14.5),
                  ),
                  value: s.headGestures,
                  onChanged: (v) => ctrl.stageYfySetting(
                    YfySettingId.headGestures,
                    v ? 0x10 : 0x00,
                  ),
                ),
              LiquidGlassSwitchRow(
                title: const Text(
                  '充电仓开盖/充电提示音',
                  style: TextStyle(color: Color(0xFF1C1C1E), fontSize: 14.5),
                ),
                value: s.caseChime,
                onChanged: (v) => ctrl.stageYfySetting(YfySettingId.caseChime, v ? 1 : 0),
              ),
              LiquidGlassSwitchRow(
                title: const Text(
                  '语音唤醒 ("嘿 Siri")',
                  style: TextStyle(color: Color(0xFF1C1C1E), fontSize: 14.5),
                ),
                value: s.heySiri,
                onChanged: (v) => ctrl.stageYfySetting(YfySettingId.heySiri, v ? 1 : 0),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

      ],
    );
  }
}

class _DisconnectedLanding extends StatelessWidget {
  final StudioController ctrl;

  const _DisconnectedLanding({required this.ctrl});

  static const List<_LiquidMenuOption<String>> _transportOptions = [
    _LiquidMenuOption(
      value: 'auto',
      label: '智能双栈',
      subtitle: '自动选择最优通道',
      icon: Icons.auto_awesome_rounded,
    ),
    _LiquidMenuOption(
      value: 'spp',
      label: 'RFCOMM 高速',
      subtitle: 'Android 优先高速直连',
      icon: Icons.speed_rounded,
    ),
    _LiquidMenuOption(
      value: 'ble',
      label: 'BLE GATT',
      subtitle: '低功耗蓝牙通用通道',
      icon: Icons.bluetooth_rounded,
    ),
  ];

  String _currentTransportLabel(String value) {
    return _transportOptions
        .firstWhere((e) => e.value == value, orElse: () => _transportOptions.first)
        .label;
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
      children: [
        _GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  // 标记 2：替换为图三白色主体图标，配合 iOS 26 蓝紫液态玻璃底避免与白底融合
                  Container(
                    width: 56,
                    height: 56,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF007AFF), Color(0xFF5856D6)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF007AFF).withValues(alpha: 0.28),
                          blurRadius: 14,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Image.asset(
                      'assets/icons/icon_connect_logo.png',
                      fit: BoxFit.contain,
                    ),
                  ),
                  const SizedBox(width: 14),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 标记 2 右侧标题改为「连接蓝牙耳机」
                        Text(
                          '连接蓝牙耳机',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF1C1C1E),
                            letterSpacing: -0.3,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          '支持洛达 AB1563E (S82/S62)、1562AE、1571AM 等悦虎全系主板',
                          style: TextStyle(fontSize: 12.5, color: Color(0xFF8E8E93)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF2F2F7),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '连接前准备事项',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF007AFF),
                      ),
                    ),
                    SizedBox(height: 6),
                    Text(
                      '1. 先在手机系统蓝牙设置中配对并连接好耳机音频\n'
                      '2. 将左右两只耳机同时从充电仓取出\n'
                      '3. 彻底划掉后台正在运行的官方 FlyCC / CloudCC（避免独占 RACE 通道）',
                      style: TextStyle(fontSize: 12.5, height: 1.55, color: Color(0xFF3A3A3C)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              // 标记 1：改为单个按钮 + 点击弹出图二样式的 iOS 26 液态玻璃二级菜单
              if (ctrl.supportsSpp && ctrl.supportsBle) ...[
                Row(
                  children: [
                    const Text(
                      '蓝牙协议栈',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFF1C1C1E),
                      ),
                    ),
                    const Spacer(),
                    _LiquidGlassMenuButton<String>(
                      currentLabel: _currentTransportLabel(ctrl.preferredTransport),
                      selectedValue: ctrl.preferredTransport,
                      options: _transportOptions,
                      onSelected: ctrl.setPreferredTransport,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
              ],
              // 已移除「1563E 虚拟真机」按钮，扫描按钮改为全宽
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton.icon(
                  onPressed: ctrl.isConnecting
                      ? null
                      : (ctrl.isScanning ? ctrl.stopScan : ctrl.refreshPairedAndScan),
                  icon: Icon(
                    ctrl.isScanning ? Icons.stop_rounded : Icons.bluetooth_searching_rounded,
                  ),
                  label: Text(
                    ctrl.isScanning ? '停止扫描' : '扫描已配对与附近悦虎耳机',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (ctrl.isConnecting)
          const Padding(
            padding: EdgeInsets.all(28),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (ctrl.discoveredDevices.isEmpty)
          _GlassCard(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Column(
                children: [
                  const Icon(
                    Icons.headphones_battery_rounded,
                    size: 42,
                    color: Color(0xFFC7C7CC),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    '点击上方「扫描已配对与附近悦虎耳机」开始连接',
                    style: TextStyle(fontSize: 13.5, color: Color(0xFF6C6C70)),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    ctrl.platformName == 'ios'
                        ? 'iOS 端采用洛达 CoreBluetooth BLE GATT 免 MFi 直连协议'
                        : 'Android 端优先采用悦虎原厂 RFCOMM SPP 高速通道，自动回退 BLE GATT',
                    style: const TextStyle(fontSize: 11.5, color: Color(0xFF8E8E93)),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          )
        else
          _GlassCard(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
                  child: Text(
                    '发现设备 (${ctrl.discoveredDevices.length})',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF8E8E93),
                    ),
                  ),
                ),
                ...List.generate(ctrl.discoveredDevices.length, (i) {
                  final dev = ctrl.discoveredDevices[i];
                  return Column(
                    children: [
                      if (i > 0)
                        const Divider(
                          height: 1,
                          indent: 68,
                          color: Color(0xFFE5E5EA),
                        ),
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                        leading: CircleAvatar(
                          backgroundColor: dev.hasAirohaUuid
                              ? const Color(0xFF007AFF).withValues(alpha: 0.12)
                              : const Color(0xFFF2F2F7),
                          child: Icon(
                            dev.transport == 'ble'
                                ? Icons.bluetooth_rounded
                                : Icons.headphones_rounded,
                            color: dev.hasAirohaUuid
                                ? const Color(0xFF007AFF)
                                : const Color(0xFF8E8E93),
                          ),
                        ),
                        title: Text(
                          dev.name,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF1C1C1E),
                          ),
                        ),
                        subtitle: Text(
                          '${dev.transport.toUpperCase()} · ${dev.bonded ? "系统已配对" : "附近广播"}${dev.hasAirohaUuid ? " · 已识别洛达 RACE 服务" : ""}',
                          style: const TextStyle(fontSize: 12, color: Color(0xFF8E8E93)),
                        ),
                        trailing: FilledButton.tonal(
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF007AFF).withValues(alpha: 0.12),
                            foregroundColor: const Color(0xFF007AFF),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                          onPressed: () => ctrl.connectRealDevice(dev),
                          child: const Text(
                            '连接',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                    ],
                  );
                }),
              ],
            ),
          ),
      ],
    );
  }
}

/// iOS 26 液态玻璃二级菜单选项模型
class _LiquidMenuOption<T> {
  final T value;
  final String label;
  final String? subtitle;
  final IconData icon;

  const _LiquidMenuOption({
    required this.value,
    required this.label,
    required this.icon,
    this.subtitle,
  });
}

/// 单个液态玻璃按钮：点击后弹出类似图二 iOS 26 液态玻璃毛玻璃二级菜单
class _LiquidGlassMenuButton<T> extends StatefulWidget {
  final String currentLabel;
  final T selectedValue;
  final List<_LiquidMenuOption<T>> options;
  final ValueChanged<T> onSelected;

  const _LiquidGlassMenuButton({
    required this.currentLabel,
    required this.selectedValue,
    required this.options,
    required this.onSelected,
  });

  @override
  State<_LiquidGlassMenuButton<T>> createState() => _LiquidGlassMenuButtonState<T>();
}

class _LiquidGlassMenuButtonState<T> extends State<_LiquidGlassMenuButton<T>> {
  bool _pressed = false;

  Future<void> _showLiquidMenu() async {
    final picked = await showGeneralDialog<T>(
      context: context,
      barrierDismissible: true,
      barrierLabel: '关闭菜单',
      barrierColor: Colors.black.withValues(alpha: 0.16),
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (dialogCtx, _, __) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
                child: Material(
                  color: Colors.transparent,
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 320),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.78),
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.92),
                        width: 1.2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.14),
                          blurRadius: 36,
                          offset: const Offset(0, 14),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Padding(
                          padding: EdgeInsets.fromLTRB(20, 16, 20, 8),
                          child: Row(
                            children: [
                              Text(
                                '请选择选项',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF6C6C70),
                                ),
                              ),
                            ],
                          ),
                        ),
                        ...List.generate(widget.options.length, (i) {
                          final opt = widget.options[i];
                          final active = opt.value == widget.selectedValue;
                          return Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (i > 0)
                                Divider(
                                  height: 0.6,
                                  indent: 20,
                                  endIndent: 20,
                                  color: Colors.black.withValues(alpha: 0.07),
                                ),
                              InkWell(
                                borderRadius: BorderRadius.circular(18),
                                onTap: () => Navigator.of(dialogCtx).pop(opt.value),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                                  child: Row(
                                    children: [
                                      Icon(
                                        opt.icon,
                                        size: 21,
                                        color: active
                                            ? const Color(0xFF007AFF)
                                            : const Color(0xFF1C1C1E),
                                      ),
                                      const SizedBox(width: 14),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              opt.label,
                                              style: TextStyle(
                                                fontSize: 15.5,
                                                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                                                color: active
                                                    ? const Color(0xFF007AFF)
                                                    : const Color(0xFF1C1C1E),
                                              ),
                                            ),
                                            if (opt.subtitle != null)
                                              Text(
                                                opt.subtitle!,
                                                style: const TextStyle(
                                                  fontSize: 11.5,
                                                  color: Color(0xFF8E8E93),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                      if (active)
                                        const Icon(
                                          Icons.check_rounded,
                                          size: 20,
                                          color: Color(0xFF007AFF),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          );
                        }),
                        const SizedBox(height: 6),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
      transitionBuilder: (_, animation, __, child) {
        final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutBack);
        return FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.9, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
    );

    if (picked != null) {
      widget.onSelected(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: _showLiquidMenu,
      child: AnimatedScale(
        scale: _pressed ? 0.94 : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOutCubic,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF007AFF).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: const Color(0xFF007AFF).withValues(alpha: 0.25),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.currentLabel,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF007AFF),
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(
                    Icons.unfold_more_rounded,
                    size: 16,
                    color: Color(0xFF007AFF),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LatencyQuickTuner extends StatefulWidget {
  final StudioController ctrl;
  const _LatencyQuickTuner({required this.ctrl});

  @override
  State<_LatencyQuickTuner> createState() => _LatencyQuickTunerState();
}

class _LatencyQuickTunerState extends State<_LatencyQuickTuner> {
  late double _gameMs;

  @override
  void initState() {
    super.initState();
    _gameMs = (widget.ctrl.a2dpGameMs ?? 85).toDouble();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              '游戏模式底层缓冲延迟 (0xE440)',
              style: TextStyle(fontSize: 12, color: Color(0xFF8E8E93)),
            ),
            Text(
              '${_gameMs.round()} ms',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Color(0xFF007AFF),
              ),
            ),
          ],
        ),
        Slider(
          value: _gameMs.clamp(60, 140),
          min: 60,
          max: 140,
          divisions: 16,
          onChanged: (v) => setState(() => _gameMs = v),
          onChangeEnd: (v) {
            final normal = widget.ctrl.a2dpNormalMs ?? 140;
            widget.ctrl.setA2dpLatency(normal, v.round());
          },
        ),
      ],
    );
  }
}

class _GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const _GlassCard({
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.95),
              width: 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          padding: padding,
          child: Material(
            type: MaterialType.transparency,
            child: child,
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final IconData icon;
  final String title;

  const _SectionHeader({required this.icon, required this.title});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 19, color: const Color(0xFF007AFF)),
        const SizedBox(width: 8),
        Text(
          title,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: Color(0xFF1C1C1E),
          ),
        ),
      ],
    );
  }
}

class _BatteryTile extends StatelessWidget {
  final String label;
  final int? percent;
  final bool charging;
  final IconData icon;

  const _BatteryTile({
    required this.label,
    required this.percent,
    required this.charging,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final pct = percent;
    final color = pct == null
        ? const Color(0xFF8E8E93)
        : pct <= 20
            ? const Color(0xFFFF3B30)
            : const Color(0xFF34C759);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF2F2F7),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: const Color(0xFF8E8E93)),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(fontSize: 11, color: Color(0xFF8E8E93)),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (charging) const Icon(Icons.bolt_rounded, size: 15, color: Color(0xFFFF9500)),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            pct != null ? '$pct%' : '未在位',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: pct != null ? const Color(0xFF1C1C1E) : const Color(0xFF8E8E93),
            ),
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: pct != null ? (pct / 100.0).clamp(0.0, 1.0) : 0.0,
              minHeight: 5,
              backgroundColor: const Color(0xFFD1D1D6),
              valueColor: AlwaysStoppedAnimation(color),
            ),
          ),
        ],
      ),
    );
  }
}

class _AncModeButton extends StatefulWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _AncModeButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_AncModeButton> createState() => _AncModeButtonState();
}

class _AncModeButtonState extends State<_AncModeButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _pressed ? 0.93 : 1.0,
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              gradient: widget.selected
                  ? const LinearGradient(
                      colors: [Color(0xFF007AFF), Color(0xFF5856D6)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    )
                  : null,
              color: widget.selected ? null : const Color(0xFFF2F2F7),
              borderRadius: BorderRadius.circular(14),
              boxShadow: widget.selected
                  ? [
                      BoxShadow(
                        color: const Color(0xFF007AFF).withValues(alpha: 0.25),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : null,
            ),
            child: Column(
              children: [
                Icon(
                  widget.icon,
                  size: 22,
                  color: widget.selected ? Colors.white : const Color(0xFF6C6C70),
                ),
                const SizedBox(height: 5),
                Text(
                  widget.label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: widget.selected ? FontWeight.w700 : FontWeight.w500,
                    color: widget.selected ? Colors.white : const Color(0xFF3A3A3C),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DropdownSettingRow extends StatelessWidget {
  final String title;
  final int value;
  final List<DropdownMenuItem<int>> items;
  final ValueChanged<int> onChanged;

  const _DropdownSettingRow({
    required this.title,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  String _labelOf(DropdownMenuItem<int> item) {
    final child = item.child;
    if (child is Text && child.data != null) return child.data!;
    return item.value?.toString() ?? '';
  }

  @override
  Widget build(BuildContext context) {
    final options = items
        .where((e) => e.value != null)
        .map((e) => LiquidMenuOption<int>(
              value: e.value!,
              label: _labelOf(e),
              icon: Icons.touch_app_rounded,
            ))
        .toList();
    final matched = items.firstWhere(
      (e) => e.value == value,
      orElse: () => items.first,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            flex: 4,
            child: Text(
              title,
              style: const TextStyle(fontSize: 13.5, color: Color(0xFF1C1C1E)),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 5,
            child: LiquidGlassMenuButton<int>(
              currentLabel: _labelOf(matched),
              options: options,
              selectedValue: value,
              onSelected: onChanged,
              expand: true,
            ),
          ),
        ],
      ),
    );
  }
}

class _CommitSliderRow extends StatefulWidget {
  final String label;
  final double value;
  final String unit;
  final ValueChanged<double> onCommit;

  const _CommitSliderRow({
    required this.label,
    required this.value,
    required this.unit,
    required this.onCommit,
  });

  @override
  State<_CommitSliderRow> createState() => _CommitSliderRowState();
}

class _CommitSliderRowState extends State<_CommitSliderRow> {
  late double _val;
  bool _dragging = false;

  @override
  void initState() {
    super.initState();
    _val = widget.value;
  }

  @override
  void didUpdateWidget(covariant _CommitSliderRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_dragging) {
      _val = widget.value;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(widget.label, style: const TextStyle(fontSize: 13.5, color: Color(0xFF1C1C1E))),
            Text(
              '${_val.round()}${widget.unit}',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFF007AFF),
              ),
            ),
          ],
        ),
        Slider(
          value: _val.clamp(0, 100),
          min: 0,
          max: 100,
          onChangeStart: (_) => _dragging = true,
          onChanged: (v) => setState(() => _val = v),
          onChangeEnd: (v) {
            _dragging = false;
            widget.onCommit(v);
          },
        ),
      ],
    );
  }
}