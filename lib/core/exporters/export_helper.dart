import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

class ExportPlatformHelper {
  ExportPlatformHelper._();

  static Future<String?> saveOrShareBytes({
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
  }) async {
    if (Platform.isAndroid || Platform.isIOS) {
      final tmp = await getTemporaryDirectory();
      final outFile = File(p.join(tmp.path, fileName));
      await outFile.writeAsBytes(bytes, flush: true);
      await Share.shareXFiles(
        [XFile(outFile.path, mimeType: mimeType, name: fileName)],
        subject: fileName,
      );
      return outFile.path;
    }

    // Windows Desktop: prompt save dialog defaulting cleanly to D:\LedgR
    final savedPath = await FilePicker.platform.saveFile(
      dialogTitle: 'Save $fileName',
      fileName: fileName,
      initialDirectory: Directory(r'D:\LedgR').existsSync() ? r'D:\LedgR' : r'D:\',
    );
    if (savedPath == null || savedPath.trim().isEmpty) return null;
    final outFile = File(savedPath);
    await outFile.writeAsBytes(bytes, flush: true);
    return outFile.path;
  }
}
