import 'dart:async';
import 'dart:typed_data';

import 'fota_package.dart';
import 'race_protocol.dart';

class DumpPreset {
  final String id;
  final String title;
  final String subtitle;
  final int startAddr;
  final int length;

  const DumpPreset({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.startAddr,
    required this.length,
  });

  String get sizeLabel => length >= 0x100000
      ? '${(length / 0x100000).toStringAsFixed(0)} MB'
      : '${(length / 1024).toStringAsFixed(0)} KB';
}

/// Chip-accurate 4 MB SPI Flash partition layout for Airoha AB1563E / AB1562 (`S82`, `S62`, `S505`).
const List<DumpPreset> ab1563eDumpPresets = [
  DumpPreset(
    id: 'rofs-chimes',
    title: 'ROFS 提示音分区 (624 KB)',
    subtitle: '0x1A6000 · 提取原机连接/降噪提示音音频包用于自定义替换',
    startAddr: 0x001A6000,
    length: 0x0009C000,
  ),
  DumpPreset(
    id: 'nvdm-config',
    title: 'NVDM / NVKEY 配置区 (44 KB)',
    subtitle: '0x19B000 · 备份全机 EQ、声学校准、序列号与触控配置',
    startAddr: 0x0019B000,
    length: 0x0000B000,
  ),
  DumpPreset(
    id: 'bootloader',
    title: 'Bootloader 引导区 (80 KB)',
    subtitle: '0x000000 · 分区表与底层启动引导备份',
    startAddr: 0x00000000,
    length: 0x00014000,
  ),
  DumpPreset(
    id: 'full-4mb',
    title: '1563E 整机 4MB 完整镜像',
    subtitle: '0x000000 · 完整 SPI Flash 全量只读提取备份',
    startAddr: 0x00000000,
    length: 0x00400000,
  ),
];

/// 8 MB SPI Flash partition layout for Airoha AB1571AM (`S865`, `S705`, `S605`).
const List<DumpPreset> ab1571DumpPresets = [
  DumpPreset(
    id: 'rofs-chimes',
    title: 'ROFS 提示音分区 (192 KB)',
    subtitle: '0x46F000 · 提取 1571AM 提示音资源分区',
    startAddr: 0x0046F000,
    length: 0x00030000,
  ),
  DumpPreset(
    id: 'nvdm-config',
    title: 'NVDM / NVKEY 配置区 (128 KB)',
    subtitle: '0x7E0000 · 备份全机参数与声学校准',
    startAddr: 0x007E0000,
    length: 0x00020000,
  ),
  DumpPreset(
    id: 'bootloader',
    title: 'Bootloader 引导区 (80 KB)',
    subtitle: '0x000000 · 引导头与分区表备份',
    startAddr: 0x00000000,
    length: 0x00014000,
  ),
  DumpPreset(
    id: 'full-8mb',
    title: '1571AM 整机 8MB 完整镜像',
    subtitle: '0x000000 · 8 MB SPI Flash 全量提取',
    startAddr: 0x00000000,
    length: 0x00800000,
  ),
];

List<DumpPreset> getDumpPresetsForChip(String? chipName, String? projectCode) {
  final hint = '${chipName ?? ''} ${projectCode ?? ''}'.toUpperCase();
  if (RegExp(r'AB157\d|\bS865\b|\bS705\b|\bS605\b').hasMatch(hint)) {
    return ab1571DumpPresets;
  }
  return ab1563eDumpPresets;
}

class DumpProgress {
  final int pagesRead;
  final int pagesTotal;
  final int bytesRead;
  final int bytesTotal;
  final double percent;

  const DumpProgress({
    required this.pagesRead,
    required this.pagesTotal,
    required this.bytesRead,
    required this.bytesTotal,
    required this.percent,
  });
}

class CancellationToken {
  bool _cancelled = false;
  bool get isCancelled => _cancelled;
  void cancel() => _cancelled = true;
}

/// Read-only SPI Flash dumper (`RACE 0x0403 STORAGE_PAGE_READ`, 256 bytes/page).
class FlashDumper {
  static bool _matchesReadReply(RaceFrame f, int storageType, int addr) {
    if (f.cmd != RaceCmd.storagePageRead || f.type != raceTypeResponse) return false;
    if (f.payload.length < 8) return f.payload.isNotEmpty && f.payload[0] != 0;
    if (f.payload[1] != (storageType & 0xFF)) return false;
    if (f.payload[0] == 0 && f.payload.length != 8 + 256) return false;
    final replyAddr = ByteData.sublistView(f.payload).getUint32(4, Endian.little);
    return replyAddr == addr;
  }

  static Future<Uint8List> dumpRegion(
    RaceClient race, {
    required int startAddr,
    required int length,
    int storageType = 0,
    PeerDestination? partnerPeer,
    CancellationToken? cancelToken,
    required void Function(DumpProgress) onProgress,
  }) async {
    if (startAddr < 0 || startAddr % 256 != 0) {
      throw ArgumentError('起始地址必须按 256 字节页对齐 (例如 0x1A6000)');
    }
    if (length <= 0 || length % 256 != 0 || startAddr + length > 0x01000000) {
      throw ArgumentError('读取长度必须为 256 字节整数倍且不超过 16 MB');
    }

    final pageCount = length ~/ 256;
    final out = Uint8List(pageCount * 256)..fillRange(0, pageCount * 256, 0xFF);

    for (int i = 0; i < pageCount; i++) {
      if (cancelToken?.isCancelled == true) {
        throw StateError('已取消固件提取 (已读取 $i / $pageCount 页)');
      }
      final addr = startAddr + i * 256;
      final reqPayload = Uint8List(6);
      reqPayload[0] = storageType & 0xFF;
      reqPayload[1] = 0x01;
      ByteData.sublistView(reqPayload).setUint32(2, addr, Endian.little);
      final reqFrame = buildRaceFrame(RaceCmd.storagePageRead, payload: reqPayload);

      RaceFrame? resp;
      Object? lastErr;
      for (int attempt = 0; attempt < 3; attempt++) {
        try {
          if (partnerPeer != null) {
            resp = await race.relayRaceFrame(
              reqFrame,
              partnerPeer,
              expectedInnerCmd: RaceCmd.storagePageRead,
              expectedInnerType: raceTypeResponse,
              timeoutMs: 4500,
              matchInner: (inf) => _matchesReadReply(inf, storageType, addr),
            );
          } else {
            resp = await race.request(
              reqFrame,
              (f) => _matchesReadReply(f, storageType, addr),
              timeoutMs: 3000,
            );
          }
          break;
        } catch (e) {
          lastErr = e;
          await Future.delayed(Duration(milliseconds: 250 * (attempt + 1)));
        }
      }

      if (resp == null || resp.payload.isEmpty || resp.payload[0] != 0 || resp.payload.length < 264) {
        throw StateError(
          '读取 Flash 页 0x${addr.toRadixString(16).toUpperCase()} 失败: ${lastErr ?? "status=${resp?.payload.firstOrNull}"}',
        );
      }

      out.setRange(i * 256, (i + 1) * 256, resp.payload.sublist(8, 264));

      if (i % 8 == 0 || i + 1 == pageCount) {
        onProgress(
          DumpProgress(
            pagesRead: i + 1,
            pagesTotal: pageCount,
            bytesRead: (i + 1) * 256,
            bytesTotal: length,
            percent: ((i + 1) / pageCount) * 100.0,
          ),
        );
      }
    }
    return out;
  }
}

class FotaFlashProgress {
  final String stage;
  final int percent;
  final String message;
  final int? budIndex; // 1 = Agent, 2 = Partner
  final int? pagesWritten;
  final int? pagesTotal;

  const FotaFlashProgress({
    required this.stage,
    required this.percent,
    required this.message,
    this.budIndex,
    this.pagesWritten,
    this.pagesTotal,
  });
}

class FotaFlashPlanOptions {
  final String? deviceProject;
  final String? deviceChip;
  final String? agentSide; // "left" | "right"
  final int? batteryAgent;
  final int? batteryPartner;
  final int minBatteryPercent;
  final bool allowCustomProjectOverride;
  final bool singleUnitOnly;
  final CancellationToken? cancelToken;
  final void Function(FotaFlashProgress) onProgress;

  const FotaFlashPlanOptions({
    this.deviceProject,
    this.deviceChip,
    this.agentSide,
    this.batteryAgent,
    this.batteryPartner,
    this.minBatteryPercent = 25,
    this.allowCustomProjectOverride = false,
    this.singleUnitOnly = false,
    this.cancelToken,
    required this.onProgress,
  });
}

class _Partition1562 {
  final int recipient;
  final int storageType;
  final int startAddr;
  final int length;

  const _Partition1562({
    required this.recipient,
    required this.storageType,
    required this.startAddr,
    required this.length,
  });
}

const int _rxFotaStatusErrorCmd = 0x1C91;

bool _is1562Ok(int status) => status == 0 || status == 0xD0 || status == 0xD1;

void _throwIfRx1C91Error(RaceFrame frame, String budLabel) {
  if (frame.cmd != _rxFotaStatusErrorCmd) return;
  final st = frame.payload.isNotEmpty ? frame.payload[0] : 0xFF;
  if (st != 0x00) {
    final hex = st.toRadixString(16).toUpperCase().padLeft(2, '0');
    throw StateError('[$budLabel] 收到耳机 RX 0x1C91 错误状态 (0x$hex)，已立即中止刷入并退出进度条');
  }
}

bool _isAllFF(Uint8List page) {
  for (int i = 0; i < page.length; i++) {
    if (page[i] != 0xFF) return false;
  }
  return true;
}

List<({int addr, Uint8List data})> _buildNonBlankPages(Uint8List image, int baseAddr) {
  final totalPages = (image.length + 255) ~/ 256;
  final pages = <({int addr, Uint8List data})>[];
  for (int i = 0; i < totalPages; i++) {
    final start = i * 256;
    final end = (start + 256 < image.length) ? (start + 256) : image.length;
    final page = Uint8List(256)..fillRange(0, 256, 0xFF);
    page.setRange(0, end - start, image.sublist(start, end));
    // Always write page 0 (contains SHA-256 header!) and any non-0xFF page
    if (i == 0 || !_isAllFF(page)) {
      pages.add((addr: baseAddr + start, data: page));
    }
  }
  return pages;
}

Uint8List _build1562PageProgramFrame(int storageType, int addr, Uint8List page256) {
  final payload = Uint8List(2 + 261);
  payload[0] = storageType & 0xFF;
  payload[1] = 1; // libfota1562 writes 1 page per packet
  payload[2] = crc8Airoha(page256);
  ByteData.sublistView(payload).setUint32(3, addr, Endian.little);
  payload.setRange(7, 263, page256);
  return buildRaceFrame(RaceCmd.storagePageProgram, payload: payload);
}

Uint8List _build157xBatchPageProgramFrame(
  int storageType,
  List<({int addr, Uint8List data})> batch, {
  required bool useFotaHead,
}) {
  final payload = Uint8List(2 + batch.length * 261);
  final bd = ByteData.sublistView(payload);
  payload[0] = storageType & 0xFF;
  payload[1] = batch.length;
  for (int i = 0; i < batch.length; i++) {
    final base = 2 + i * 261;
    payload[base] = crc8Airoha(batch[i].data);
    bd.setUint32(base + 1, batch[i].addr, Endian.little);
    payload.setRange(base + 5, base + 261, batch[i].data);
  }
  return buildRaceFrame(
    RaceCmd.storagePageProgram,
    payload: payload,
    head: useFotaHead ? raceHeadFota : raceHead,
  );
}

/// Hardware FOTA Flasher supporting:
/// 1. Airoha AB1563E / AB1562 (`libfota1562` `0x05` frames) Dual-Bud L+R & Unified FOTA
/// 2. Airoha AB1571AM (`libfota1568` `0x15` frames) MCSync Dual-Bud TWS FOTA
/// 3. Single-Unit AB1563E / AB1562 / AB1561M FOTA
class AirohaFotaFlasher {
  static const int _sectorSize = 4096;
  static const List<int> _retryBackoffMs = [500, 1500, 3500];

  static void _verifySafetyGates({
    required FotaPackageInfo agentPkg,
    required FotaPackageInfo partnerPkg,
    required FotaFlashPlanOptions opts,
  }) {
    if (!agentPkg.sha256Valid) {
      throw StateError('主固件包头部 SHA-256 校验未通过，请先点击「一键重算修复自制包 SHA-256」后再刷入！');
    }
    if (!partnerPkg.sha256Valid) {
      throw StateError('副耳固件包头部 SHA-256 校验未通过，请先重算修复包头 SHA-256！');
    }

    // Cross-silicon protection (never allow AB1571 image onto AB1563E or vice-versa!)
    final devFamily = classifyAirohaChipFamily(opts.deviceChip);
    if (devFamily != AirohaChipFamily.unknown &&
        agentPkg.chipFamily != AirohaChipFamily.unknown &&
        devFamily != agentPkg.chipFamily) {
      throw StateError(
        '硬件芯片架构不匹配：当前耳机为 ${opts.deviceChip} ($devFamily)，但固件包目标芯片为 ${agentPkg.targetChip} (${agentPkg.chipFamily})，已拦截以防变砖！',
      );
    }

    // Project match check (can be overridden in Developer Custom Firmware mode when chip family matches)
    if (!opts.allowCustomProjectOverride &&
        opts.deviceProject != null &&
        agentPkg.targetProject != null &&
        opts.deviceProject!.toUpperCase() != agentPkg.targetProject!.toUpperCase()) {
      throw StateError(
        '板型项目代号不一致：当前耳机为 ${opts.deviceProject}，固件包为 ${agentPkg.targetProject}。若这是你修改过版本号的自制同芯片固件，请开启「自制固件开发者模式」。',
      );
    }

    // Battery safety check
    final aBat = opts.batteryAgent;
    final pBat = opts.batteryPartner;
    if (aBat != null && aBat < opts.minBatteryPercent) {
      throw StateError('主耳电量过低 ($aBat% < ${opts.minBatteryPercent}%)，请先充电后再刷入');
    }
    if (!opts.singleUnitOnly && pBat != null && pBat < opts.minBatteryPercent) {
      throw StateError('副耳电量过低 ($pBat% < ${opts.minBatteryPercent}%)，请先充电后再刷入');
    }
  }

  /// Auto-selects the right FOTA protocol for 1563E Pro3 (`libfota1562`) vs 1571AM (`libfota1568`),
  /// aligns Left & Right images if dual L+R files were loaded, stages & verifies SHA-256 on hardware,
  /// and returns a `commit()` closure so the user can either auto-commit or two-step confirm!
  static Future<({FotaPackageInfo agentPkg, Future<void> Function() commit})> stageFirmware({
    required RaceClient race,
    required Uint8List primaryBytes,
    String? primaryFilename,
    Uint8List? secondaryBytes,
    String? secondaryFilename,
    required FotaFlashPlanOptions options,
  }) async {
    final pkg1 = inspectFotaPackage(primaryBytes, filename: primaryFilename);
    final pkg2 = secondaryBytes != null
        ? inspectFotaPackage(secondaryBytes, filename: secondaryFilename)
        : pkg1;

    // Resolve Left / Right mapping if two distinct L+R packages were supplied
    Uint8List agentBytes = primaryBytes;
    Uint8List partnerBytes = secondaryBytes ?? primaryBytes;
    FotaPackageInfo agentPkg = pkg1;
    FotaPackageInfo partnerPkg = pkg2;

    if (secondaryBytes != null) {
      final side = options.agentSide ?? await race.getAudioChannel();
      if (side == null) {
        throw StateError('无法确认当前主连接耳机是左耳还是右耳 (0x0CD4/0xF2B5)，已阻止左右分包刷入以防刷反。');
      }
      final p1Side = pkg1.sideHint;
      final p2Side = pkg2.sideHint;
      if (p1Side != null && p2Side != null && p1Side != p2Side) {
        if (p1Side != side) {
          // Swap so Agent gets the image matching its physical side!
          agentBytes = secondaryBytes;
          partnerBytes = primaryBytes;
          agentPkg = pkg2;
          partnerPkg = pkg1;
        }
      }
    }

    _verifySafetyGates(agentPkg: agentPkg, partnerPkg: partnerPkg, opts: options);

    final devFamily = classifyAirohaChipFamily(options.deviceChip);
    final is157x = devFamily == AirohaChipFamily.ab157x ||
        agentPkg.chipFamily == AirohaChipFamily.ab157x;

    if (options.singleUnitOnly) {
      return _stageSingle1562(
        race: race,
        data: agentBytes,
        pkg: agentPkg,
        options: options,
      );
    }

    if (is157x && secondaryBytes == null) {
      return _stageTws157x(
        race: race,
        data: agentBytes,
        pkg: agentPkg,
        options: options,
      );
    }

    // Default for AB1563E Pro3 (`S82`), `S62`, `AB1562AE` (`S505`), etc.: `libfota1562` dual-bud!
    return _stageDual1562(
      race: race,
      agentData: agentBytes,
      partnerData: partnerBytes,
      agentPkg: agentPkg,
      options: options,
    );
  }

  static _Partition1562 _parse1562Partition(Uint8List payload, String budLabel) {
    if (payload.length < 13 || payload[0] != 0 || payload[1] < 1) {
      throw StateError('$budLabel 查询 FOTA 分区失败 (len=${payload.length})');
    }
    final bd = ByteData.sublistView(payload);
    return _Partition1562(
      recipient: payload[2],
      storageType: payload[4],
      startAddr: bd.getUint32(5, Endian.little),
      length: bd.getUint32(9, Endian.little),
    );
  }

  static Future<({FotaPackageInfo agentPkg, Future<void> Function() commit})> _stageDual1562({
    required RaceClient race,
    required Uint8List agentData,
    required Uint8List partnerData,
    required FotaPackageInfo agentPkg,
    required FotaFlashPlanOptions options,
  }) async {
    void checkCancel() {
      if (options.cancelToken?.isCancelled == true) {
        throw StateError('用户已中止刷机（尚未发送提交指令，原固件完好无损）');
      }
    }

    options.onProgress(
      const FotaFlashProgress(
        stage: 'preflight',
        percent: 1,
        message: '正在检测双耳 TWS 组队链路 (0x0D00)...',
      ),
    );

    PeerDestination? peer;
    for (int i = 0; i < 4; i++) {
      checkCancel();
      peer = await race.getPeerDestination(timeoutMs: 1500);
      if (peer != null) break;
      await Future.delayed(const Duration(milliseconds: 400));
    }
    if (peer == null) {
      throw StateError('未检测到另一只耳机组队在线！请将左右两只耳机同时从充电仓取出后再刷入双耳固件。');
    }
    final activePeer = peer;

    Future<RaceFrame> sendBudCmd(
      bool isPartner,
      int cmd,
      Uint8List payload,
      int expectedType, {
      int timeoutMs = 6000,
      bool Function(RaceFrame)? matchInner,
      bool acceptRx1C91 = true,
    }) async {
      checkCancel();
      final inner = buildRaceFrame(cmd, payload: payload);
      if (isPartner) {
        return race.relayRaceFrame(
          inner,
          activePeer,
          expectedInnerCmd: cmd,
          expectedInnerType: expectedType,
          timeoutMs: timeoutMs,
          matchInner: matchInner,
        );
      }
      return race.request(
        inner,
        (f) =>
            (acceptRx1C91 && f.cmd == _rxFotaStatusErrorCmd) ||
            (f.cmd == cmd && f.type == expectedType && (matchInner == null || matchInner(f))),
        timeoutMs: timeoutMs,
      );
    }

    Future<_Partition1562> flashOneBud({
      required bool isPartner,
      required Uint8List image,
      required String budLabel,
      required int basePct,
      required int spanPct,
    }) async {
      final budIdx = isPartner ? 2 : 1;
      options.onProgress(
        FotaFlashProgress(
          stage: 'query-partition',
          percent: basePct,
          budIndex: budIdx,
          message: '[$budLabel] 查询 1563E FOTA 暂存分区 (0x1C00)...',
        ),
      );

      final partResp = await sendBudCmd(
        isPartner,
        RaceCmd.fotaPartitionInfo,
        Uint8List.fromList([0x01, 0xFF, 0x00]),
        raceTypeIndication,
      );
      _throwIfRx1C91Error(partResp, budLabel);
      final part = _parse1562Partition(partResp.payload, budLabel);
      final eraseLen = ((image.length + _sectorSize - 1) ~/ _sectorSize) * _sectorSize;
      if (part.length > 0 && eraseLen > part.length) {
        throw StateError('[$budLabel] 固件包体积 (${image.length} B) 超出 FOTA 分区容量 (${part.length} B)！');
      }

      options.onProgress(
        FotaFlashProgress(
          stage: 'start-transaction',
          percent: basePct + 1,
          budIndex: budIdx,
          message: '[$budLabel] 启动 FOTA 事务并解锁暂存闪存 (0x1C08 / 0x0430)...',
        ),
      );

      final s1 = await sendBudCmd(
        isPartner,
        RaceCmd.fotaStart,
        Uint8List.fromList([0x01, 0xFF]),
        raceTypeIndication,
      );
      _throwIfRx1C91Error(s1, budLabel);
      if (s1.payload.isNotEmpty && !_is1562Ok(s1.payload[0])) {
        throw StateError('[$budLabel] FOTA Start 被拒绝 (0x${s1.payload[0].toRadixString(16)})');
      }

      final s2 = await sendBudCmd(
        isPartner,
        RaceCmd.fotaStartTransaction,
        Uint8List.fromList([0x01, part.recipient]),
        raceTypeIndication,
      );
      _throwIfRx1C91Error(s2, budLabel);
      if (s2.payload.isNotEmpty && !_is1562Ok(s2.payload[0])) {
        throw StateError('[$budLabel] FOTA Transaction 被拒绝 (0x${s2.payload[0].toRadixString(16)})');
      }

      final s3 = await sendBudCmd(
        isPartner,
        RaceCmd.storageLockUnlock,
        Uint8List.fromList([0x01, part.recipient, part.storageType, 0x00]),
        raceTypeIndication,
      );
      _throwIfRx1C91Error(s3, budLabel);
      if (s3.payload.isNotEmpty && !_is1562Ok(s3.payload[0])) {
        throw StateError('[$budLabel] Flash 分区解锁失败 (0x${s3.payload[0].toRadixString(16)})');
      }

      // Erase 4 KB sectors
      final sectors = eraseLen ~/ _sectorSize;
      final eraseSpan = (spanPct * 0.2).round();
      for (int s = 0; s < sectors; s++) {
        checkCancel();
        final addr = part.startAddr + s * _sectorSize;
        final ep = Uint8List(11);
        ep[0] = 0x01;
        ep[1] = part.recipient;
        ep[2] = part.storageType;
        final bd = ByteData.sublistView(ep);
        bd.setUint32(3, addr, Endian.little);
        bd.setUint32(7, _sectorSize, Endian.little);

        bool erased = false;
        for (int attempt = 0; attempt <= _retryBackoffMs.length; attempt++) {
          if (attempt > 0) {
            await Future.delayed(Duration(milliseconds: _retryBackoffMs[attempt - 1]));
          }
          try {
            final er = await sendBudCmd(
              isPartner,
              RaceCmd.storagePartitionErase,
              ep,
              raceTypeIndication,
              timeoutMs: 8000,
              matchInner: (f) =>
                  f.payload.length < 8 ||
                  ByteData.sublistView(f.payload).getUint32(4, Endian.little) == addr,
            );
            _throwIfRx1C91Error(er, budLabel);
            if (er.payload.isEmpty || _is1562Ok(er.payload[0])) {
              erased = true;
              break;
            }
          } on StateError {
            rethrow;
          } catch (_) {}
        }
        if (!erased) {
          throw StateError('[$budLabel] 擦除扇区 0x${addr.toRadixString(16)} 失败');
        }
        if (s % 6 == 0 || s + 1 == sectors) {
          options.onProgress(
            FotaFlashProgress(
              stage: 'erase',
              percent: basePct + 2 + (((s + 1) / sectors) * eraseSpan).round(),
              budIndex: budIdx,
              message: '[$budLabel] 擦除暂存扇区 ${s + 1} / $sectors...',
            ),
          );
        }
      }

      // Program 256-byte pages with Airoha bit-reversed CRC-8
      final pages = _buildNonBlankPages(image, part.startAddr);
      final writeStartPct = basePct + 2 + eraseSpan;
      final writeSpan = (spanPct - eraseSpan - 4).clamp(1, 50);

      for (int i = 0; i < pages.length; i++) {
        checkCancel();
        final pg = pages[i];
        final frame = _build1562PageProgramFrame(part.storageType, pg.addr, pg.data);
        bool written = false;

        for (int attempt = 0; attempt <= _retryBackoffMs.length; attempt++) {
          if (attempt > 0) {
            await Future.delayed(Duration(milliseconds: _retryBackoffMs[attempt - 1]));
          }
          try {
            final pr = isPartner
                ? await race.relayRaceFrame(
                    frame,
                    activePeer,
                    expectedInnerCmd: RaceCmd.storagePageProgram,
                    expectedInnerType: raceTypeResponse,
                    timeoutMs: 8000,
                    matchInner: (f) =>
                        f.payload.length < 7 ||
                        ByteData.sublistView(f.payload).getUint32(3, Endian.little) == pg.addr,
                  )
                : await race.request(
                    frame,
                    (f) =>
                        f.cmd == _rxFotaStatusErrorCmd ||
                        (f.cmd == RaceCmd.storagePageProgram &&
                            f.type == raceTypeResponse &&
                            (f.payload.length < 7 ||
                                ByteData.sublistView(f.payload).getUint32(3, Endian.little) == pg.addr)),
                    timeoutMs: 6000,
                  );
            _throwIfRx1C91Error(pr, budLabel);
            final count = pr.payload.length >= 3 ? pr.payload[2] : 1;
            if ((pr.payload.isEmpty || _is1562Ok(pr.payload[0])) && count > 0) {
              written = true;
              break;
            }
          } on StateError {
            rethrow;
          } catch (_) {}
        }

        if (!written) {
          throw StateError('[$budLabel] 写入 Flash 页 0x${pg.addr.toRadixString(16)} 失败');
        }

        if (i % 16 == 0 || i + 1 == pages.length) {
          options.onProgress(
            FotaFlashProgress(
              stage: 'program',
              percent: writeStartPct + (((i + 1) / pages.length) * writeSpan).round(),
              budIndex: budIdx,
              pagesWritten: i + 1,
              pagesTotal: pages.length,
              message: '[$budLabel] 正在刷写固件页 ${i + 1} / ${pages.length}...',
            ),
          );
        }
      }

      // Hardware SHA-256 integrity check (`0x1C01` or immediate RX `0x1C91` error)
      options.onProgress(
        FotaFlashProgress(
          stage: 'integrity-check',
          percent: basePct + spanPct - 2,
          budIndex: budIdx,
          message: '[$budLabel] 硬件校验 SHA-256 完整性 (0x1C01)...',
        ),
      );

      final checkResp = await sendBudCmd(
        isPartner,
        RaceCmd.fotaIntegrityCheck,
        Uint8List.fromList([0x01, part.recipient, part.storageType]),
        raceTypeIndication,
        timeoutMs: 25000,
      );
      _throwIfRx1C91Error(checkResp, budLabel);
      if (checkResp.payload.isEmpty || checkResp.payload[0] != 0) {
        throw StateError(
          '[$budLabel] 耳机端固件完整性校验未通过 (status=0x${checkResp.payload.isNotEmpty ? checkResp.payload[0].toRadixString(16) : "FF"})！暂存区未激活，原系统安全。',
        );
      }

      // Mark ready state `0x0311`
      final stateResp = await sendBudCmd(
        isPartner,
        RaceCmd.fotaWriteState,
        Uint8List.fromList([0x01, part.recipient, 0x11, 0x03]),
        raceTypeIndication,
      );
      _throwIfRx1C91Error(stateResp, budLabel);
      if (stateResp.payload.isNotEmpty && !_is1562Ok(stateResp.payload[0])) {
        throw StateError('[$budLabel] 写入就绪状态 0x0311 失败');
      }

      return part;
    }

    final agentPart = await flashOneBud(
      isPartner: false,
      image: agentData,
      budLabel: '主耳 Agent',
      basePct: 2,
      spanPct: 47,
    );

    final partnerPart = await flashOneBud(
      isPartner: true,
      image: partnerData,
      budLabel: '副耳 Partner',
      basePct: 50,
      spanPct: 47,
    );

    options.onProgress(
      const FotaFlashProgress(
        stage: 'ready-to-commit',
        percent: 98,
        message: '双耳固件均已刷写并通过硬件 SHA-256 校验，随时可提交重启生效！',
      ),
    );

    Future<void> commit() async {
      options.onProgress(
        const FotaFlashProgress(
          stage: 'committing',
          percent: 99,
          message: '正在向副耳与主耳发送 DualCommit (0x1C02) 切换新固件...',
        ),
      );
      // Send Commit to Partner FIRST via 0x0D01 relay, then Agent SECOND direct!
      final partnerCommitInner = buildRaceFrame(
        RaceCmd.fotaCommit,
        payload: Uint8List.fromList([0x01, partnerPart.recipient]),
      );
      try {
        await race.sendRaw(buildRelayFrame(partnerCommitInner, activePeer));
        await Future.delayed(const Duration(milliseconds: 250));
      } catch (_) {}

      final agentCommit = buildRaceFrame(
        RaceCmd.fotaCommit,
        payload: Uint8List.fromList([0x01, agentPart.recipient]),
      );
      try {
        await race.sendRaw(agentCommit);
      } catch (_) {}

      options.onProgress(
        const FotaFlashProgress(
          stage: 'complete',
          percent: 100,
          message: '刷入完成！耳机正在重启并搬运新固件，请放入充电仓关盖静置 30 秒后重新连接。',
        ),
      );
    }

    return (agentPkg: agentPkg, commit: commit);
  }

  static Future<({FotaPackageInfo agentPkg, Future<void> Function() commit})> _stageSingle1562({
    required RaceClient race,
    required Uint8List data,
    required FotaPackageInfo pkg,
    required FotaFlashPlanOptions options,
  }) async {
    void checkCancel() {
      if (options.cancelToken?.isCancelled == true) {
        throw StateError('已取消单耳刷写');
      }
    }

    options.onProgress(
      const FotaFlashProgress(
        stage: 'query-partition',
        percent: 3,
        message: '查询单机 FOTA 暂存分区 (0x1C00)...',
      ),
    );
    final partResp = await race.request(
      buildRaceFrame(RaceCmd.fotaPartitionInfo, payload: Uint8List.fromList([0x01, 0xFF, 0x00])),
      (f) => f.cmd == _rxFotaStatusErrorCmd || (f.cmd == RaceCmd.fotaPartitionInfo && f.type == raceTypeIndication),
      timeoutMs: 5000,
    );
    _throwIfRx1C91Error(partResp, '当前耳机');
    final part = _parse1562Partition(partResp.payload, '当前耳机');
    final eraseLen = ((data.length + _sectorSize - 1) ~/ _sectorSize) * _sectorSize;
    if (part.length > 0 && eraseLen > part.length) {
      throw StateError('固件体积超出 FOTA 暂存区大小');
    }

    final startResp = await race.request(
      buildRaceFrame(RaceCmd.fotaStart, payload: Uint8List.fromList([0x01, 0xFF])),
      (f) => f.cmd == _rxFotaStatusErrorCmd || (f.cmd == RaceCmd.fotaStart && f.type == raceTypeIndication),
    );
    _throwIfRx1C91Error(startResp, '当前耳机');
    if (startResp.payload.isNotEmpty && !_is1562Ok(startResp.payload[0])) {
      throw StateError('FOTA Start 被拒绝 (0x${startResp.payload[0].toRadixString(16)})');
    }

    final txResp = await race.request(
      buildRaceFrame(RaceCmd.fotaStartTransaction, payload: Uint8List.fromList([0x01, part.recipient])),
      (f) => f.cmd == _rxFotaStatusErrorCmd || (f.cmd == RaceCmd.fotaStartTransaction && f.type == raceTypeIndication),
    );
    _throwIfRx1C91Error(txResp, '当前耳机');
    if (txResp.payload.isNotEmpty && !_is1562Ok(txResp.payload[0])) {
      throw StateError('FOTA Transaction 被拒绝 (0x${txResp.payload[0].toRadixString(16)})');
    }

    final unlockResp = await race.request(
      buildRaceFrame(
        RaceCmd.storageLockUnlock,
        payload: Uint8List.fromList([0x01, part.recipient, part.storageType, 0x00]),
      ),
      (f) => f.cmd == _rxFotaStatusErrorCmd || (f.cmd == RaceCmd.storageLockUnlock && f.type == raceTypeIndication),
    );
    _throwIfRx1C91Error(unlockResp, '当前耳机');
    if (unlockResp.payload.isNotEmpty && !_is1562Ok(unlockResp.payload[0])) {
      throw StateError('Flash 分区解锁失败 (0x${unlockResp.payload[0].toRadixString(16)})');
    }

    final sectors = eraseLen ~/ _sectorSize;
    for (int s = 0; s < sectors; s++) {
      checkCancel();
      final addr = part.startAddr + s * _sectorSize;
      final ep = Uint8List(11);
      ep[0] = 0x01;
      ep[1] = part.recipient;
      ep[2] = part.storageType;
      ByteData.sublistView(ep)
        ..setUint32(3, addr, Endian.little)
        ..setUint32(7, _sectorSize, Endian.little);
      final eraseResp = await race.request(
        buildRaceFrame(RaceCmd.storagePartitionErase, payload: ep),
        (f) => f.cmd == _rxFotaStatusErrorCmd || (f.cmd == RaceCmd.storagePartitionErase && f.type == raceTypeIndication),
        timeoutMs: 8000,
      );
      _throwIfRx1C91Error(eraseResp, '当前耳机');
      if (eraseResp.payload.isNotEmpty && !_is1562Ok(eraseResp.payload[0])) {
        throw StateError('擦除扇区 0x${addr.toRadixString(16)} 失败 (0x${eraseResp.payload[0].toRadixString(16)})');
      }
      if (s % 6 == 0 || s + 1 == sectors) {
        options.onProgress(
          FotaFlashProgress(
            stage: 'erase',
            percent: 6 + (((s + 1) / sectors) * 14).round(),
            message: '擦除扇区 ${s + 1} / $sectors...',
          ),
        );
      }
    }

    final pages = _buildNonBlankPages(data, part.startAddr);
    for (int i = 0; i < pages.length; i++) {
      checkCancel();
      final pg = pages[i];
      final pr = await race.request(
        _build1562PageProgramFrame(part.storageType, pg.addr, pg.data),
        (f) => f.cmd == _rxFotaStatusErrorCmd || (f.cmd == RaceCmd.storagePageProgram && f.type == raceTypeResponse),
        timeoutMs: 5000,
      );
      _throwIfRx1C91Error(pr, '当前耳机');
      if (pr.payload.isNotEmpty && !_is1562Ok(pr.payload[0])) {
        throw StateError('写入页 0x${pg.addr.toRadixString(16)} 失败 (0x${pr.payload[0].toRadixString(16)})');
      }
      if (i % 16 == 0 || i + 1 == pages.length) {
        options.onProgress(
          FotaFlashProgress(
            stage: 'program',
            percent: 20 + (((i + 1) / pages.length) * 72).round(),
            pagesWritten: i + 1,
            pagesTotal: pages.length,
            message: '正在写入页 ${i + 1} / ${pages.length}...',
          ),
        );
      }
    }

    options.onProgress(
      const FotaFlashProgress(
        stage: 'integrity-check',
        percent: 94,
        message: '正在执行硬件 SHA-256 校验 (0x1C01)...',
      ),
    );

    final check = await race.request(
      buildRaceFrame(
        RaceCmd.fotaIntegrityCheck,
        payload: Uint8List.fromList([0x01, part.recipient, part.storageType]),
      ),
      (f) => f.cmd == _rxFotaStatusErrorCmd || (f.cmd == RaceCmd.fotaIntegrityCheck && f.type == raceTypeIndication),
      timeoutMs: 25000,
    );
    _throwIfRx1C91Error(check, '当前耳机');
    if (check.payload.isEmpty || check.payload[0] != 0) {
      final st = check.payload.isNotEmpty ? check.payload[0].toRadixString(16).toUpperCase().padLeft(2, '0') : 'FF';
      throw StateError('硬件 SHA-256 校验失败 (status=0x$st)，已中止刷入');
    }

    final stateResp = await race.request(
      buildRaceFrame(
        RaceCmd.fotaWriteState,
        payload: Uint8List.fromList([0x01, part.recipient, 0x11, 0x02]),
      ),
      (f) => f.cmd == _rxFotaStatusErrorCmd || (f.cmd == RaceCmd.fotaWriteState && f.type == raceTypeIndication),
    );
    _throwIfRx1C91Error(stateResp, '当前耳机');
    if (stateResp.payload.isNotEmpty && !_is1562Ok(stateResp.payload[0])) {
      throw StateError('写入就绪状态失败 (0x${stateResp.payload[0].toRadixString(16)})');
    }

    options.onProgress(
      const FotaFlashProgress(
        stage: 'ready-to-commit',
        percent: 98,
        message: '单机固件校验通过，可提交重启生效！',
      ),
    );

    return (
      agentPkg: pkg,
      commit: () async {
        options.onProgress(
          const FotaFlashProgress(
            stage: 'committing',
            percent: 99,
            message: '正在提交固件更新 (0x1C02)...',
          ),
        );
        try {
          await race.sendRaw(
            buildRaceFrame(RaceCmd.fotaCommit, payload: Uint8List.fromList([0x01, part.recipient])),
          );
        } catch (_) {}
        options.onProgress(
          const FotaFlashProgress(
            stage: 'complete',
            percent: 100,
            message: '提交完成！设备正在重启应用新固件。',
          ),
        );
      },
    );
  }

  static Future<({FotaPackageInfo agentPkg, Future<void> Function() commit})> _stageTws157x({
    required RaceClient race,
    required Uint8List data,
    required FotaPackageInfo pkg,
    required FotaFlashPlanOptions options,
  }) async {
    void checkCancel() {
      if (options.cancelToken?.isCancelled == true) {
        throw StateError('已取消 AB157x 双耳同步刷机');
      }
    }

    final peer = await race.getPeerDestination();
    if (peer == null) {
      throw StateError('AB157x 双耳同步升级需要左右两只耳机同时在线');
    }

    final partResp = await race.request(
      buildRaceFrame(RaceCmd.fotaTwsQueryPartition, payload: Uint8List.fromList([0x00])),
      (f) => f.cmd == _rxFotaStatusErrorCmd || (f.cmd == RaceCmd.fotaTwsQueryPartition && f.type == raceTypeIndication),
      timeoutMs: 5000,
    );
    _throwIfRx1C91Error(partResp, 'AB157x TWS');
    if (partResp.payload.length < 20 || partResp.payload[0] != 0) {
      throw StateError('AB157x TWS 分区查询失败');
    }
    final bd = ByteData.sublistView(partResp.payload);
    final storage = partResp.payload[2];
    final agentStart = bd.getUint32(3, Endian.little);
    final agentLen = bd.getUint32(7, Endian.little);
    final partnerStart = bd.getUint32(12, Endian.little);
    final eraseLen = ((data.length + _sectorSize - 1) ~/ _sectorSize) * _sectorSize;
    if (agentLen > _sectorSize && eraseLen > agentLen - _sectorSize) {
      throw StateError('固件体积超出 AB157x FOTA 分区容量');
    }

    bool useFotaHead = true;
    Uint8List fotaFrame(int cmd, [Uint8List? p]) =>
        buildRaceFrame(cmd, payload: p, head: useFotaHead ? raceHeadFota : raceHead);

    final startResp = await race.request(
      fotaFrame(RaceCmd.fotaStart, Uint8List.fromList([0x03, 0x01])),
      (f) => f.cmd == _rxFotaStatusErrorCmd || (f.cmd == RaceCmd.fotaStart && f.type != raceTypeRequest),
    );
    _throwIfRx1C91Error(startResp, 'AB157x TWS');
    if (startResp.payload.isNotEmpty && startResp.payload[0] != 0) {
      useFotaHead = false;
    }

    await race.request(
      fotaFrame(RaceCmd.fotaStartTransaction),
      (f) => f.cmd == _rxFotaStatusErrorCmd || (f.cmd == RaceCmd.fotaStartTransaction && f.type == raceTypeResponse),
    ).then((f) => _throwIfRx1C91Error(f, 'AB157x TWS'));
    await race.request(
      fotaFrame(RaceCmd.fotaTwsStartTransaction),
      (f) => f.cmd == _rxFotaStatusErrorCmd || (f.cmd == RaceCmd.fotaTwsStartTransaction && f.type == raceTypeIndication),
    ).then((f) => _throwIfRx1C91Error(f, 'AB157x TWS'));
    await race.request(
      fotaFrame(RaceCmd.fotaWriteState, Uint8List.fromList([0x00, 0x03])),
      (f) => f.cmd == _rxFotaStatusErrorCmd || (f.cmd == RaceCmd.fotaWriteState && f.type == raceTypeResponse),
    ).then((f) => _throwIfRx1C91Error(f, 'AB157x TWS'));
    await race.request(
      fotaFrame(RaceCmd.fotaTwsWriteState, Uint8List.fromList([0x00, 0x03, 0x00, 0x03])),
      (f) => f.cmd == _rxFotaStatusErrorCmd || (f.cmd == RaceCmd.fotaTwsWriteState && f.type == raceTypeIndication),
    ).then((f) => _throwIfRx1C91Error(f, 'AB157x TWS'));

    final sectors = eraseLen ~/ _sectorSize;
    final pBase = partnerStart == 0 ? agentStart : partnerStart;
    for (int s = 0; s < sectors; s++) {
      checkCancel();
      final ep = Uint8List(18);
      ep[0] = storage;
      ep[9] = storage;
      ByteData.sublistView(ep)
        ..setUint32(1, _sectorSize, Endian.little)
        ..setUint32(5, agentStart + s * _sectorSize, Endian.little)
        ..setUint32(10, _sectorSize, Endian.little)
        ..setUint32(14, pBase + s * _sectorSize, Endian.little);
      final er = await race.request(
        fotaFrame(RaceCmd.storageDualErase, ep),
        (f) => f.cmd == _rxFotaStatusErrorCmd || (f.cmd == RaceCmd.storageDualErase && f.type == raceTypeIndication),
        timeoutMs: 8000,
      );
      _throwIfRx1C91Error(er, 'AB157x TWS');
      if (s % 6 == 0 || s + 1 == sectors) {
        options.onProgress(
          FotaFlashProgress(
            stage: 'erase',
            percent: 6 + (((s + 1) / sectors) * 14).round(),
            message: '双耳同步擦除扇区 ${s + 1} / $sectors...',
          ),
        );
      }
    }

    for (final st in [0x0301, 0x0310]) {
      final lo = st & 0xFF;
      final hi = (st >> 8) & 0xFF;
      final r = await race.request(
        fotaFrame(RaceCmd.fotaWriteState, Uint8List.fromList([lo, hi])),
        (f) => f.cmd == _rxFotaStatusErrorCmd || (f.cmd == RaceCmd.fotaWriteState && f.type == raceTypeResponse),
      );
      _throwIfRx1C91Error(r, 'AB157x TWS');
      if (st == 0x0301) {
        final tr = await race.request(
          fotaFrame(RaceCmd.fotaTwsWriteState, Uint8List.fromList([lo, hi, lo, hi])),
          (f) => f.cmd == _rxFotaStatusErrorCmd || (f.cmd == RaceCmd.fotaTwsWriteState && f.type == raceTypeIndication),
        );
        _throwIfRx1C91Error(tr, 'AB157x TWS');
      }
    }

    final pages = _buildNonBlankPages(data, agentStart);
    for (int i = 0; i < pages.length; i += 2) {
      checkCancel();
      final batch = pages.sublist(i, (i + 2 < pages.length) ? (i + 2) : pages.length);
      final pr = await race.request(
        _build157xBatchPageProgramFrame(storage, batch, useFotaHead: useFotaHead),
        (f) => f.cmd == _rxFotaStatusErrorCmd || (f.cmd == RaceCmd.storagePageProgram && f.type == raceTypeResponse),
        timeoutMs: 6000,
      );
      _throwIfRx1C91Error(pr, 'AB157x TWS');
      final done = i + batch.length;
      if ((i ~/ 2) % 8 == 0 || done == pages.length) {
        options.onProgress(
          FotaFlashProgress(
            stage: 'program',
            percent: 20 + ((done / pages.length) * 72).round(),
            pagesWritten: done,
            pagesTotal: pages.length,
            message: '双耳镜像同步写入 $done / ${pages.length} 页...',
          ),
        );
      }
    }

    final pCheck = await race.request(
      fotaFrame(RaceCmd.fotaIntegrityCheck, Uint8List.fromList([0x01, 0x01, storage])),
      (f) => f.cmd == _rxFotaStatusErrorCmd || (f.cmd == RaceCmd.fotaIntegrityCheck && f.type == raceTypeIndication),
      timeoutMs: 25000,
    );
    _throwIfRx1C91Error(pCheck, '副耳 Partner');
    if (pCheck.payload.isEmpty || pCheck.payload[0] != 0) {
      throw StateError('副耳 SHA-256 完整性校验未通过');
    }
    final twsState = await race.request(
      fotaFrame(RaceCmd.fotaTwsWriteState, Uint8List.fromList([0x11, 0x03, 0x11, 0x03])),
      (f) => f.cmd == _rxFotaStatusErrorCmd || (f.cmd == RaceCmd.fotaTwsWriteState && f.type == raceTypeIndication),
    );
    _throwIfRx1C91Error(twsState, 'AB157x TWS');
    final aCheck = await race.request(
      fotaFrame(RaceCmd.fotaIntegrityCheck, Uint8List.fromList([0x01, 0x00, storage])),
      (f) => f.cmd == _rxFotaStatusErrorCmd || (f.cmd == RaceCmd.fotaIntegrityCheck && f.type == raceTypeIndication),
      timeoutMs: 25000,
    );
    _throwIfRx1C91Error(aCheck, '主耳 Agent');
    if (aCheck.payload.isEmpty || aCheck.payload[0] != 0) {
      throw StateError('主耳 SHA-256 完整性校验未通过');
    }
    final aState = await race.request(
      fotaFrame(RaceCmd.fotaWriteState, Uint8List.fromList([0x11, 0x03])),
      (f) => f.cmd == _rxFotaStatusErrorCmd || (f.cmd == RaceCmd.fotaWriteState && f.type == raceTypeResponse),
    );
    _throwIfRx1C91Error(aState, '主耳 Agent');

    options.onProgress(
      const FotaFlashProgress(
        stage: 'ready-to-commit',
        percent: 98,
        message: '双耳 TWS 固件均已校验通过，可立即提交安装！',
      ),
    );

    return (
      agentPkg: pkg,
      commit: () async {
        options.onProgress(
          const FotaFlashProgress(
            stage: 'committing',
            percent: 99,
            message: '正在发送 TWS Commit (0x1C11)...',
          ),
        );
        try {
          await race.sendRaw(fotaFrame(RaceCmd.fotaTwsCommit));
        } catch (_) {}
        options.onProgress(
          const FotaFlashProgress(
            stage: 'complete',
            percent: 100,
            message: '双耳升级指令已提交！请放入充电仓关盖静置 30 秒完成重启。',
          ),
        );
      },
    );
  }
}