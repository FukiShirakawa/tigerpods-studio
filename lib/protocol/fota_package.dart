import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:http/http.dart' as http;

import 'race_protocol.dart';
import 'yfy_controller.dart';

class FotaMover {
  final int srcOffset;
  final int length;
  final int dstAddress;

  const FotaMover({
    required this.srcOffset,
    required this.length,
    required this.dstAddress,
  });
}

enum AirohaChipFamily { ab1562, ab1568, ab157x, ab155x, unknown }

AirohaChipFamily classifyAirohaChipFamily(String? chip) {
  if (chip == null || chip.trim().isEmpty) return AirohaChipFamily.unknown;
  final u = chip.toUpperCase();
  if (RegExp(r'AB157[\dX]|AB158[\dX]').hasMatch(u)) return AirohaChipFamily.ab157x;
  if (RegExp(r'AB156[58]|MT\d{4}').hasMatch(u)) return AirohaChipFamily.ab1568;
  if (RegExp(r'AB156[123]').hasMatch(u)) return AirohaChipFamily.ab1562;
  if (RegExp(r'AB155\d').hasMatch(u)) return AirohaChipFamily.ab155x;
  return AirohaChipFamily.unknown;
}

class FotaPackageInfo {
  final int fileSize;
  final String headerSha256;
  final String computedSha256;
  final bool sha256Valid;
  final int compressionType;
  final String? version;
  final String? targetProject;
  final String? targetChip;
  final String? targetBoard;
  final List<FotaMover> movers;
  final List<String> regionShas;
  final bool nvdmIncompatible;
  final AirohaChipFamily chipFamily;
  final String? sideHint; // "left" | "right" | null

  const FotaPackageInfo({
    required this.fileSize,
    required this.headerSha256,
    required this.computedSha256,
    required this.sha256Valid,
    required this.compressionType,
    required this.version,
    required this.targetProject,
    required this.targetChip,
    required this.targetBoard,
    required this.movers,
    required this.regionShas,
    required this.nvdmIncompatible,
    required this.chipFamily,
    this.sideHint,
  });

  bool get isRofsOnly {
    if (movers.length == 1) {
      final dst = movers.first.dstAddress;
      if (dst == 0x1EA000 || dst == 0x1A6000 || dst == 0x46F000) return true;
    }
    return version != null && RegExp(r'(?:^|[._-])FS$', caseSensitive: false).hasMatch(version!.trim());
  }
}

String? detectFotaSideHint({String? filename, String? version, String? board}) {
  for (final s in [filename ?? '', version ?? '', board ?? '']) {
    if (s.isEmpty) continue;
    if (RegExp(r'(?:^|[_\-\s.])(L|LEFT)(?:[_\-\s.]|$)', caseSensitive: false).hasMatch(s)) {
      return 'left';
    }
    if (RegExp(r'(?:^|[_\-\s.])(R|RIGHT)(?:[_\-\s.]|$)', caseSensitive: false).hasMatch(s)) {
      return 'right';
    }
  }
  return null;
}

String computeSha256Hex(Uint8List bytes) {
  return crypto.sha256.convert(bytes).toString().toLowerCase();
}

/// Inspect an Airoha FOTA `.bin` image: verifies the 32-byte header SHA-256 digest
/// against `data[0x100..]` and decodes all TLV metadata records (`0x0011..0x00F0`).
FotaPackageInfo inspectFotaPackage(Uint8List data, {String? filename}) {
  if (data.length < 0x1100) {
    throw FormatException('固件体积过小 (${data.length} B)，不是有效的洛达 FOTA 镜像 (至少需要 4.25 KB)');
  }

  final headerSha256 = toHex(Uint8List.sublistView(data, 0, 32));
  final computedSha256 = computeSha256Hex(Uint8List.sublistView(data, 0x100));
  final sha256Valid = headerSha256 == computedSha256;

  int compressionType = -1;
  String? version;
  String? targetChip;
  String? targetBoard;
  final movers = <FotaMover>[];
  final regionShas = <String>[];
  bool nvdmIncompatible = false;

  final bd = ByteData.sublistView(data);
  int off = 0x100;
  final limit = data.length < 0x1000 ? data.length : 0x1000;

  while (off + 4 <= limit) {
    final rtype = bd.getUint16(off, Endian.little);
    final rlen = bd.getUint16(off + 2, Endian.little);
    if (rtype == 0xFFFF || rtype == 0 || off + 4 + rlen > 0x1000) {
      break;
    }
    final val = Uint8List.sublistView(data, off + 4, off + 4 + rlen);
    final vbd = ByteData.sublistView(val);

    if (rtype == 0x0011 && val.length >= 2) {
      compressionType = val[0];
    } else if (rtype == 0x0013) {
      version = decodePrintableAscii(val);
    } else if (rtype == 0x0012 && val.length >= 4) {
      final count = vbd.getUint32(0, Endian.little);
      for (int i = 0; i < count && 4 + (i + 1) * 12 <= val.length; i++) {
        movers.add(
          FotaMover(
            srcOffset: vbd.getUint32(4 + i * 12, Endian.little),
            length: vbd.getUint32(4 + i * 12 + 4, Endian.little),
            dstAddress: vbd.getUint32(4 + i * 12 + 8, Endian.little),
          ),
        );
      }
    } else if (rtype == 0x0014 && val.length >= 4) {
      final count = vbd.getUint32(0, Endian.little);
      for (int i = 0; i < count && 4 + (i + 1) * 32 <= val.length; i++) {
        regionShas.add(toHex(Uint8List.sublistView(val, 4 + i * 32, 4 + (i + 1) * 32)));
      }
    } else if (rtype == 0x0020) {
      targetChip = decodePrintableAscii(val);
    } else if (rtype == 0x0021) {
      targetBoard = decodePrintableAscii(val);
    } else if (rtype == 0x00F0 && val.isNotEmpty) {
      nvdmIncompatible = val[0] != 0;
    }

    off += 4 + rlen;
  }

  final targetProject = extractYfyProjectCode(version) ?? extractYfyProjectCode(filename);
  final chipFamily = classifyAirohaChipFamily(
    targetChip ?? (targetProject != null ? knownFlyccProjects[targetProject]?.chip : null),
  );
  final sideHint = detectFotaSideHint(filename: filename, version: version, board: targetBoard);

  return FotaPackageInfo(
    fileSize: data.length,
    headerSha256: headerSha256,
    computedSha256: computedSha256,
    sha256Valid: sha256Valid,
    compressionType: compressionType,
    version: version,
    targetProject: targetProject,
    targetChip: targetChip,
    targetBoard: targetBoard,
    movers: movers,
    regionShas: regionShas,
    nvdmIncompatible: nvdmIncompatible,
    chipFamily: chipFamily,
    sideHint: sideHint,
  );
}

/// Update TLV `0x0013` version string (if requested and fits within the `0x100..0x1000` TLV header)
/// and recalculate the 32-byte FOTA header SHA-256 digest (`bytes[0..31] = SHA256(bytes[0x100..])`)
/// for user-built custom Airoha OTA packages.
Uint8List updateCustomFotaHeader(Uint8List source, {String? customVersion}) {
  if (source.length < 0x1100) {
    throw const FormatException('FOTA 固件长度不足 0x1100 字节');
  }
  final out = Uint8List.fromList(source);

  if (customVersion != null && customVersion.trim().isNotEmpty) {
    final newVerBytes = ascii.encode(customVersion.trim());
    // Rebuild TLV block inside 0x100..0x1000 while keeping payload >= 0x1000 untouched
    final bd = ByteData.sublistView(out);
    final tlvs = <({int type, Uint8List val})>[];
    int off = 0x100;
    bool replaced = false;
    while (off + 4 <= 0x1000) {
      final rtype = bd.getUint16(off, Endian.little);
      final rlen = bd.getUint16(off + 2, Endian.little);
      if (rtype == 0xFFFF || rtype == 0 || off + 4 + rlen > 0x1000) break;
      if (rtype == 0x0013) {
        final padded = Uint8List(newVerBytes.length + 1);
        padded.setRange(0, newVerBytes.length, newVerBytes);
        tlvs.add((type: rtype, val: padded));
        replaced = true;
      } else {
        tlvs.add((type: rtype, val: Uint8List.fromList(out.sublist(off + 4, off + 4 + rlen))));
      }
      off += 4 + rlen;
    }
    if (!replaced) {
      final padded = Uint8List(newVerBytes.length + 1);
      padded.setRange(0, newVerBytes.length, newVerBytes);
      tlvs.add((type: 0x0013, val: padded));
    }

    int totalTlvBytes = 2; // 0xFFFF terminator
    for (final t in tlvs) {
      totalTlvBytes += 4 + t.val.length;
    }
    if (0x100 + totalTlvBytes > 0x1000) {
      throw const FormatException('自定义版本号过长，超出 TLV 头部 0x1000 边界');
    }
    out.fillRange(0x100, 0x1000, 0xFF);
    int w = 0x100;
    final wbd = ByteData.sublistView(out);
    for (final t in tlvs) {
      wbd.setUint16(w, t.type, Endian.little);
      wbd.setUint16(w + 2, t.val.length, Endian.little);
      out.setRange(w + 4, w + 4 + t.val.length, t.val);
      w += 4 + t.val.length;
    }
  }

  // Recalculate 32-byte header SHA-256 over 0x100..EOF
  final digest = crypto.sha256.convert(Uint8List.sublistView(out, 0x100)).bytes;
  out.fillRange(0, 0x100, 0xFF);
  out.setRange(32, 0x100, source.sublist(32, 0x100));
  out.setRange(0, 32, digest);
  return out;
}

class OfficialOtaFileEntry {
  final String role; // "unified" | "left" | "right"
  final String filename;
  final String downloadUrl;

  const OfficialOtaFileEntry({
    required this.role,
    required this.filename,
    required this.downloadUrl,
  });
}

class OfficialOtaCheckResult {
  final String project;
  final String chip;
  final String currentVersion;
  final String? latestVersion;
  final bool updateAvailable;
  final List<OfficialOtaFileEntry> files;

  const OfficialOtaCheckResult({
    required this.project,
    required this.chip,
    required this.currentVersion,
    required this.latestVersion,
    required this.updateAvailable,
    required this.files,
  });
}

Map<String, String> parseFlyccXmlManifest(String xml) {
  final entries = <String, String>{};
  final reg = RegExp(r'<entry\s+key="([^"]+)">([^<]+)</entry>');
  for (final m in reg.allMatches(xml)) {
    entries[m.group(1)!.trim()] = m.group(2)!.trim();
  }
  return entries;
}

Uri _encodeSafeUri(String rawUrl) {
  // Handle unencoded spaces (e.g. `S62_cc pro_AB1563E_ENC_...`) without double-encoding `%20`
  final normalized = rawUrl.trim().replaceAll(' ', '%20');
  return Uri.parse(normalized);
}

List<String> _buildCandidateDownloadUrls(String rawUrl) {
  final candidates = <String>[];
  void addUnique(String u) {
    final trimmed = u.trim();
    if (trimmed.isNotEmpty && !candidates.contains(trimmed)) {
      candidates.add(trimmed);
    }
  }

  addUnique(rawUrl.trim().replaceAll(' ', '%20'));
  addUnique(rawUrl.trim());

  // Handle known Airoha / FlyCC vendor naming variants on 404
  if (rawUrl.endsWith('_fota.bin')) {
    addUnique('${rawUrl.substring(0, rawUrl.length - 9)}.bin'.replaceAll(' ', '%20'));
    addUnique('${rawUrl.substring(0, rawUrl.length - 9)}_fota.zip'.replaceAll(' ', '%20'));
  } else if (rawUrl.endsWith('.bin') && !rawUrl.endsWith('_fota.bin')) {
    addUnique('${rawUrl.substring(0, rawUrl.length - 4)}_fota.bin'.replaceAll(' ', '%20'));
  }

  // Also try swapping HTTP/HTTPS if vendor host fails TLS or proxy rejects path
  if (rawUrl.startsWith('${FlyccOfficialOtaClient.proxyBaseUrl}/')) {
    final tail = rawUrl.substring(FlyccOfficialOtaClient.proxyBaseUrl.length);
    addUnique('${FlyccOfficialOtaClient.directVendorHost}$tail'.replaceAll(' ', '%20'));
  }

  return candidates;
}

/// Official FlyCC OTA client: fetches stock firmware base packages for `S82` (1563E Pro3),
/// `S62` (1563E), `S505` (1562AE), `S705`/`S865` (1571AM) to use as custom ROM base or recovery.
class FlyccOfficialOtaClient {
  static const String proxyBaseUrl = 'https://ota.airpodsreplicas.com';
  static const String directVendorHost = 'http://twsfota.198509.xyz';

  static Future<OfficialOtaCheckResult> checkOfficialFirmware({
    required String version,
    String? project,
    String? chip,
    String? company,
    String? module,
  }) async {
    final resolvedProject = project ?? extractYfyProjectCode(company) ?? extractYfyProjectCode(version) ?? 'S82';
    final known = knownFlyccProjects[resolvedProject];
    final resolvedChip = chip ?? known?.chip ?? 'AB1563E';

    // 1. Try HTTPS community proxy first (handles dual-LR AB1563E & unified AB157x cleanly)
    try {
      final qp = <String, String>{
        'version': version.trim(),
        'chip': resolvedChip,
        'project': resolvedProject,
      };
      if (company != null && company.isNotEmpty) qp['company'] = company;
      if (module != null && module.isNotEmpty) qp['module'] = module;

      final uri = Uri.parse('$proxyBaseUrl/flycc/check').replace(queryParameters: qp);
      final res = await http.get(uri).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final json = jsonDecode(res.body) as Map<String, dynamic>;
        if (json['ok'] == true) {
          final rawFiles = (json['files'] as List? ?? []);
          final files = rawFiles.whereType<Map<String, dynamic>>().map((f) {
            final direct = (f['url'] ?? f['downloadUrl'] ?? '').toString().trim();
            final path = (f['proxyPath'] ?? '').toString().trim();
            final resolvedUrl = direct.startsWith('http://') || direct.startsWith('https://')
                ? direct
                : path.startsWith('http://') || path.startsWith('https://')
                    ? path
                    : '$proxyBaseUrl${path.startsWith('/') ? path : '/$path'}';
            return OfficialOtaFileEntry(
              role: (f['role'] ?? 'unified').toString(),
              filename: (f['filename'] ?? 'official_fota.bin').toString(),
              downloadUrl: _encodeSafeUri(resolvedUrl).toString(),
            );
          }).toList();
          return OfficialOtaCheckResult(
            project: (json['project'] ?? resolvedProject).toString(),
            chip: (json['chip'] ?? resolvedChip).toString(),
            currentVersion: version,
            latestVersion: json['latestVersion']?.toString(),
            updateAvailable: json['isUpdateAvailable'] == true || files.isNotEmpty,
            files: files,
          );
        }
      }
    } catch (_) {}

    // 2. Fallback to direct FlyCC XML manifest server (`twsfota.198509.xyz`)
    final baseDir = known?.baseDir ?? 'tws_fota_bin/';
    final base = '$directVendorHost/$baseDir$resolvedProject/$resolvedChip/';
    final manifestRes = await http
        .get(_encodeSafeUri('${base}fota'))
        .timeout(const Duration(seconds: 8));
    if (manifestRes.statusCode != 200) {
      throw StateError('无法连接官方固件库 (HTTP ${manifestRes.statusCode})');
    }
    final map = parseFlyccXmlManifest(utf8.decode(manifestRes.bodyBytes, allowMalformed: true));
    String? targetFolder = map[version.trim()] ?? map['V${version.trim().replaceFirst('V', '')}'];
    if (targetFolder == null && map.isNotEmpty) {
      targetFolder = map.values.last;
    }
    if (targetFolder == null) {
      return OfficialOtaCheckResult(
        project: resolvedProject,
        chip: resolvedChip,
        currentVersion: version,
        latestVersion: null,
        updateAvailable: false,
        files: const [],
      );
    }
    final cleanFolder = targetFolder.replaceAll(RegExp(r'^/+|/+$'), '');
    final shortName = cleanFolder.endsWith('_fota')
        ? cleanFolder.substring(0, cleanFolder.length - 5)
        : cleanFolder;
    final binName = '${shortName}_fota.bin';
    final fullUrl = _encodeSafeUri('$base$cleanFolder/$binName').toString();
    return OfficialOtaCheckResult(
      project: resolvedProject,
      chip: resolvedChip,
      currentVersion: version,
      latestVersion: shortName,
      updateAvailable: true,
      files: [
        OfficialOtaFileEntry(
          role: 'unified',
          filename: binName,
          downloadUrl: fullUrl,
        ),
      ],
    );
  }

  static Future<Uint8List> downloadFirmwareFile(
    String url, {
    void Function(int loaded, int total)? onProgress,
  }) async {
    final candidates = _buildCandidateDownloadUrls(url);
    int lastStatus = 0;
    String lastTriedUrl = url;

    for (final candidate in candidates) {
      lastTriedUrl = candidate;
      try {
        final req = http.Request('GET', _encodeSafeUri(candidate));
        req.headers['User-Agent'] = 'FlyCC/1.0';
        final streamed = await req.send().timeout(const Duration(seconds: 20));
        lastStatus = streamed.statusCode;
        if (streamed.statusCode == 200) {
          final total = streamed.contentLength ?? 0;
          final builder = BytesBuilder(copy: false);
          int loaded = 0;
          await for (final chunk in streamed.stream) {
            builder.add(chunk);
            loaded += chunk.length;
            onProgress?.call(loaded, total);
          }
          return builder.takeBytes();
        }
        // Drain non-200 body before trying next candidate
        await streamed.stream.drain<void>();
      } catch (_) {}
    }

    throw StateError('下载固件失败 (HTTP $lastStatus) · $lastTriedUrl');
  }
}