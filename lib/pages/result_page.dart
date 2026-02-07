import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

class ResultPage extends StatelessWidget {
  final File? imageFile;
  final Uint8List? imageBytes;
  final String disease;
  final String recommendation;

  const ResultPage({
    super.key,
    this.imageFile,
    this.imageBytes,
    required this.disease,
    required this.recommendation,
  });

  @override
  Widget build(BuildContext context) {
    Widget imageWidget;

    if (kIsWeb && imageBytes != null) {
      imageWidget = Image.memory(imageBytes!, height: 250, fit: BoxFit.cover);
    } else if (!kIsWeb && imageFile != null) {
      imageWidget = Image.file(imageFile!, height: 250, fit: BoxFit.cover);
    } else {
      imageWidget = const Icon(Icons.image, size: 100, color: Colors.grey);
    }

    return Scaffold(
      appBar: AppBar(title: const Text("Hasil Deteksi")),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            ClipRRect(
                borderRadius: BorderRadius.circular(20), child: imageWidget),
            const SizedBox(height: 16),
            Text(
              disease,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            Text(recommendation, textAlign: TextAlign.left),
          ],
        ),
      ),
    );
  }
}
