import 'dart:typed_data';
import 'package:tflite_flutter/tflite_flutter.dart';
import 'package:image/image.dart' as img;

class TFLiteService {
  Interpreter? _interpreter;

  //Membuat file model .tflite dari dalam folder assets.
  Future<void> loadModel() async {
    try {
      _interpreter =
          await Interpreter.fromAsset("assets/model/tobacco_model.tflite"); //interpreter membaca file model.
      print("🔥 Model loaded successfully");
      print("📊 Input shape: ${_interpreter?.getInputTensor(0).shape}");
      print("📊 Output shape: ${_interpreter?.getOutputTensor(0).shape}");
    } catch (e) {
      print("❌ Error loading model: $e");
      rethrow;
    }
  }

  Interpreter get interpreter {
    if (_interpreter == null) {
      throw Exception(
          "Model belum dimuat! Panggil loadModel() terlebih dahulu.");
    }
    return _interpreter!;
  }

  /// --------------------------------------------------
  /// Resize + normalize image manually : mengubah gambar mentah menjadi input tensor yang sesuai model TFLite
  /// --------------------------------------------------
  List<List<List<List<double>>>> preprocess(Uint8List bytes) {
    img.Image? image = img.decodeImage(bytes);
    if (image == null) throw Exception("Gambar gagal dibaca");

    // Resize ke 224x224
    img.Image resized = img.copyResize(image, width: 224, height: 224);

    // Buat input tensor [1, 224, 224, 3]
    List<List<List<List<double>>>> input = List.generate(
      1,
      (_) => List.generate(
        224,
        (y) => List.generate(
          224,
          (x) {
            // Gunakan getPixelSafe untuk versi image package terbaru
            final pixel = resized.getPixel(x, y);

            // Normalisasi ke 0-1
            return [
              pixel.r / 255.0,
              pixel.g / 255.0,
              pixel.b / 255.0,
            ];
          },
        ),
      ),
    );

    return input;
  }

  /// --------------------------------------------------
  /// Run inference
  /// --------------------------------------------------
  List<double> predict(Uint8List bytes) {
    if (_interpreter == null) {
      throw Exception("Model belum dimuat!");
    }

    final input = preprocess(bytes);

    // Output format: [[prob1, prob2, prob3]]
    var output = List.generate(1, (_) => List.filled(3, 0.0));

    _interpreter!.run(input, output);

    // Return hasil prediksi [prob1, prob2, prob3]
    return List<double>.from(output[0]);
  }

  /// --------------------------------------------------
  /// Get predicted class with confidence
  /// --------------------------------------------------
  Map<String, dynamic> predictWithLabel(Uint8List bytes) {
    final probabilities = predict(bytes);

    // Label kelas (sesuaikan dengan model kamu)
    final labels = ['Sehat', 'Sakit', 'Busuk']; // Ganti sesuai model

    // Cari probabilitas tertinggi
    double maxProb = probabilities[0];
    int maxIndex = 0;

    for (int i = 1; i < probabilities.length; i++) {
      if (probabilities[i] > maxProb) {
        maxProb = probabilities[i];
        maxIndex = i;
      }
    }

    return {
      'label': labels[maxIndex],
      'confidence': maxProb,
      'probabilities': {
        for (int i = 0; i < labels.length; i++) labels[i]: probabilities[i]
      }
    };
  }

  void dispose() {
    _interpreter?.close();
    _interpreter = null;
  }
}

final TFLiteService tfliteService = TFLiteService();

//Load model → ambil gambar → preprocess → kirim tensor ke model → dapatkan probabilitas → tentukan label → tampilkan ke UI.