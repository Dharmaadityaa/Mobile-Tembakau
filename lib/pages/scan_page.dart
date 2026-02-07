import 'dart:io';
import 'dart:typed_data';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:tflite_flutter/tflite_flutter.dart';
import 'package:image/image.dart' as img;
import 'package:http/http.dart' as http;
import 'package:cloud_firestore/cloud_firestore.dart';

class ScanPage extends StatefulWidget {
  const ScanPage({super.key});

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  final picker = ImagePicker();
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  File? _image;
  Interpreter? _interpreter;
  bool _isLoading = false;
  String _result = "Belum ada hasil";
  String _recommendation = "";
  bool _isLoadingRecommendation = false;

  // GANTI dengan API Key OpenAI Anda
  final String openAIKey = "";

  // Label output model
  final List<String> labels = [
    "alternaria_alternata",
    "cercospora_nicotianae",
    "healthy"
  ];

  // Label yang lebih friendly untuk user
  final Map<String, String> labelNames = {
    "alternaria_alternata": "Alternaria Alternata",
    "cercospora_nicotianae": "Cercospora Nicotianae",
    "healthy": "Sehat"
  };

  @override
  void initState() {
    super.initState();
    loadModel();
  }

  //1. memuat dan menginisialisasi model TensorFlow Lite untuk prediksi
  Future<void> loadModel() async {
    print("🔄 Mencoba load model...");

    try {
      _interpreter =
          await Interpreter.fromAsset("assets/model/tobacco_model.tflite");

      print("✅ Model berhasil dimuat!");
      print("📊 Input shape: ${_interpreter!.getInputTensor(0).shape}");
      print("📊 Output shape: ${_interpreter!.getOutputTensor(0).shape}");

      setState(() {
        _result = "Model siap digunakan";
      });
    } catch (e, stackTrace) {
      print("❌ GAGAL LOAD MODEL!");
      print("Error: $e");
      print("StackTrace: $stackTrace");

      setState(() {
        _result = "Error: Model tidak bisa dimuat\n$e";
      });
    }
  }

  // 2. Mengambil Gambar dari Kamera / Galeri
  Future<void> pickImage(ImageSource source) async {
    final picked = await picker.pickImage(source: source);

    if (picked != null) {
      setState(() {
        _image = File(picked.path);
        _recommendation = "";
      });

      print("📷 Gambar terpilih: ${picked.path}");

      if (_interpreter == null) {
        print("⚠️ Interpreter masih null, coba load ulang...");
        await loadModel();
        await Future.delayed(Duration(milliseconds: 500));

        if (_interpreter == null) {
          setState(() {
            _result = "Error: Model belum dimuat. Restart aplikasi.";
          });
          return;
        }
      }

      await runInference();
    }
  }

  //Menjalankan Prediksi Menggunakan Model
  Future<void> runInference() async {
    if (_image == null) {
      print("❌ Image null");
      return;
    }

    if (_interpreter == null) {
      print("❌ Interpreter masih null!");
      setState(() {
        _result = "Error: Model belum siap";
      });
      return;
    }

    print("✅ Mulai inference...");
    setState(() => _isLoading = true);

    //Baca gambar mentah dari file (jpg/png) diubah menjadi Objek Image untuk di proses
    try {
      Uint8List raw = File(_image!.path).readAsBytesSync();
      img.Image? oriImage = img.decodeImage(raw);

      if (oriImage == null) {
        print("❌ Gambar tidak bisa dibaca");
        setState(() => _result = "Gambar tidak bisa dibaca");
        setState(() => _isLoading = false);
        return;
      }

      print("📷 Gambar asli: ${oriImage.width}x${oriImage.height}");

      // 3. Resize + Ubah Gambar ke Tensor (300×300)
      img.Image resized = img.copyResize(oriImage, width: 300, height: 300);
      print("📐 Resize ke: 300x300");

      //Mengubah gambar jadi tensor bentuk
      var input = List.generate(
        1,
        (_) => List.generate(
          300,
          (y) => List.generate(
            300,
            (x) {
              img.Pixel px = resized.getPixel(x, y);
              return [
                px.r / 255.0,
                px.g / 255.0,
                px.b / 255.0,
              ];
            },
          ),
        ),
      );

      print("🔢 Input tensor dibuat");

      // 4. Proses Prediksi Menggunakan TFLite
      var output =
          List.generate(1, (_) => List.filled(3, 0.0)); //siapkan output tensor

      print("⚙️ Menjalankan interpreter.run()...");

      _interpreter!.run(input, output);

      print("✅ Inference selesai!");
      print("📊 Output raw: ${output[0]}");

      double maxValue = output[0][0];
      int maxIndex = 0;

      for (int i = 0; i < 3; i++) {
        double confidence = output[0][i] * 100;
        print("   Class $i (${labels[i]}): ${confidence.toStringAsFixed(2)}%");

        if (output[0][i] > maxValue) {
          maxValue = output[0][i];
          maxIndex = i;
        }
      }

      print(
          "🎯 Prediksi: ${labels[maxIndex]} (${(maxValue * 100).toStringAsFixed(2)}%)");

      setState(() {
        _result =
            "Hasil: ${labelNames[labels[maxIndex]]}\nConfidence: ${(maxValue * 100).toStringAsFixed(2)}%";
      });

      // Dapatkan rekomendasi dari OpenAI
      await getRecommendationFromOpenAI(labels[maxIndex], maxValue);

      // 🔥 SIMPAN KE FIREBASE
      await saveScanToFirebase(labels[maxIndex], maxValue);
    } catch (e, stackTrace) {
      print("❌ ERROR INFERENCE: $e");
      print("📍 StackTrace: $stackTrace");
      setState(() => _result = "Error inference: $e");
    }

    setState(() => _isLoading = false);
  }

  // 🔥 FUNGSI BARU: Simpan ke Firebase
  Future<void> saveScanToFirebase(String diseaseType, double confidence) async {
    try {
      print("💾 Menyimpan hasil scan ke Firebase...");

      await _firestore.collection('scan_history').add({
        'diseaseType': diseaseType,
        'diseaseName': labelNames[diseaseType] ?? diseaseType,
        'confidence': confidence,
        'confidencePercentage': confidence * 100,
        'recommendation': _recommendation,
        'imagePath': _image?.path ?? '',
        'timestamp': FieldValue.serverTimestamp(),
        'createdAt': DateTime.now(),
        'isOnlineRecommendation': !_recommendation.contains('Mode offline'),
      });

      print("✅ Data berhasil disimpan ke Firebase!");

      // Tampilkan snackbar
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Row(
              children: [
                Icon(Icons.check_circle, color: Colors.white),
                SizedBox(width: 12),
                Text('Hasil scan disimpan ke riwayat'),
              ],
            ),
            backgroundColor: const Color(0xFF15803D), // Green 700
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      print("❌ Error menyimpan ke Firebase: $e");

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.warning, color: Colors.white),
                const SizedBox(width: 12),
                Expanded(child: Text('Gagal menyimpan: $e')),
              ],
            ),
            backgroundColor: Colors.orange[700],
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        );
      }
    }
  }

  // mendapatkan rekomendasi dari open ai jika posisi online
  Future<void> getRecommendationFromOpenAI(
      String disease, double confidence) async {
    setState(() => _isLoadingRecommendation = true);

    try {
      print("🤖 Meminta rekomendasi dari OpenAI...");

      String prompt = "";
      if (disease == "healthy") {
        prompt =
            "Daun tembakau sehat. Berikan 3-4 poin tips menjaga kesehatan daun tembakau.";
      } else {
        String diseaseName = labelNames[disease] ?? disease;
        prompt =
            "Daun tembakau terdeteksi penyakit $diseaseName. Berikan 4-5 poin rekomendasi penanganan, penyebab, dan pencegahan.";
      }

      final response = await http.post(
        Uri.parse('https://api.openai.com/v1/chat/completions'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $openAIKey',
        },
        body: jsonEncode({
          "model": "gpt-4o-mini",
          "messages": [
            {"role": "user", "content": prompt}
          ],
          "max_tokens": 300
        }),
      );

      print("Raw response body: ${response.body}");

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final outputText =
            data["choices"]?[0]?["message"]?["content"] ?? "Tidak ada respon.";

        setState(() {
          _recommendation = outputText;
        });
      } else {
        setState(() {
          _recommendation =
              getOfflineRecommendation(disease) + "\n(Mode offline digunakan)";
        });
      }
    } catch (e) {
      print("❌ Error getting recommendation: $e");
      setState(() {
        _recommendation =
            getOfflineRecommendation(disease) + "\n(Mode offline digunakan)";
      });
    }

    setState(() => _isLoadingRecommendation = false);
  }

  String getOfflineRecommendation(String disease) {
    switch (disease) {
      case "alternaria_alternata":
        return """
Penyakit Alternaria Alternata terdeteksi.
Rekomendasi penanganan offline:

• Pangkas daun yang terinfeksi agar tidak menyebar.
• Kurangi kelembaban di area tanam, beri jarak antar tanaman.
• Gunakan fungisida berbahan dasar tembaga.
• Bersihkan gulma dan sisa tanaman yang membusuk.
""";

      case "cercospora_nicotianae":
        return """
Penyakit Cercospora Nicotianae terdeteksi.
Rekomendasi offline:

• Buang daun yang menunjukkan bercak coklat/abu.
• Tingkatkan ventilasi udara dan hindari daun lembab terlalu lama.
• Gunakan fungisida seperti mankozeb atau klorotalonil.
• Jangan menyiram dari atas (hindari percikan air ke daun).
""";

      case "healthy":
        return """
Daun tembakau terdeteksi sehat.
Tips menjaga kesehatan:

• Pastikan tanaman mendapat cahaya & sirkulasi udara cukup.
• Siram teratur, tapi hindari genangan air.
• Beri nutrisi/pupuk sesuai kebutuhan.
• Periksa hama secara rutin.
""";

      default:
        return "Rekomendasi offline tidak tersedia untuk hasil ini.";
    }
  }

  void _showResultDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: _result.contains("Sehat")
                    ? const Color(0xFFDCFCE7) // Green 100
                    : Colors.orange[50],
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                _result.contains("Sehat") ? Icons.check_circle : Icons.warning,
                color: _result.contains("Sehat")
                    ? const Color(0xFF15803D) // Green 700
                    : Colors.orange[700],
                size: 28,
              ),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                "Hasil Scan",
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_image != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: const Color(0xFFBBF7D0), // Green 200
                        width: 3,
                      ),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(13),
                      child:
                          Image.file(_image!, height: 200, fit: BoxFit.cover),
                    ),
                  ),
                ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0FDF4), // Green 50
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFFBBF7D0), // Green 200
                  ),
                ),
                child: Text(
                  _result,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF166534), // Green 800
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF16A34A), // Green 600
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Icon(
                      Icons.lightbulb,
                      color: Colors.white,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Text(
                    "Rekomendasi",
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF166534), // Green 800
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_isLoadingRecommendation)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      children: [
                        CircularProgressIndicator(
                          color: const Color(0xFF16A34A), // Green 600
                        ),
                        const SizedBox(height: 12),
                        Text(
                          "Mengambil rekomendasi...",
                          style: TextStyle(
                            color: Colors.grey[600],
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else if (_recommendation.isNotEmpty)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: const Color(0xFFDCFCE7), // Green 100
                    ),
                  ),
                  child: Text(
                    _recommendation,
                    style: const TextStyle(
                      fontSize: 14,
                      height: 1.5,
                      color: Color(0xFF166534), // Green 800
                    ),
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.grey[50],
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    "Rekomendasi tidak tersedia",
                    style: TextStyle(
                      fontStyle: FontStyle.italic,
                      color: Colors.grey[600],
                    ),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFF16A34A), // Green 600
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            ),
            child: const Text(
              "Tutup",
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _interpreter?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF0FDF4), // Green 50
      appBar: AppBar(
        title: const Text(
          "Scan Penyakit Daun Tembakau",
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        backgroundColor: const Color(0xFF16A34A), // Green 600
        elevation: 0,
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        child: Column(
          children: [
            // Header Wave Design
            Container(
              height: 80,
              decoration: const BoxDecoration(
                color: Color(0xFF16A34A), // Green 600
                borderRadius: BorderRadius.only(
                  bottomLeft: Radius.circular(40),
                  bottomRight: Radius.circular(40),
                ),
              ),
            ),
            const SizedBox(height: 20),

            // Image Container
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF16A34A).withOpacity(0.15),
                      blurRadius: 20,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                padding: const EdgeInsets.all(20),
                child: _image == null
                    ? Container(
                        width: double.infinity,
                        height: 280,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF0FDF4), // Green 50
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: const Color(0xFFBBF7D0), // Green 200
                            width: 2,
                            style: BorderStyle.solid,
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.add_photo_alternate_outlined,
                              size: 80,
                              color: const Color(0xFF16A34A).withOpacity(0.5),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              "Pilih atau ambil foto\ndaun tembakau",
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 16,
                                color: Colors.grey[600],
                                height: 1.5,
                              ),
                            ),
                          ],
                        ),
                      )
                    : ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Image.file(
                          _image!,
                          height: 280,
                          width: double.infinity,
                          fit: BoxFit.cover,
                        ),
                      ),
              ),
            ),

            const SizedBox(height: 24),

            // Result Container
            if (_result != "Belum ada hasil" &&
                _result != "Model siap digunakan")
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [
                        Color(0xFFDCFCE7), // Green 100
                        Color(0xFFF0FDF4), // Green 50
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: const Color(0xFF16A34A), // Green 600
                      width: 2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF16A34A).withOpacity(0.1),
                        blurRadius: 15,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: const Color(0xFF16A34A), // Green 600
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.analytics,
                              color: Colors.white,
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: 12),
                          const Text(
                            "Hasil Analisis",
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF166534), // Green 800
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          _result,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF166534), // Green 800
                          ),
                        ),
                      ),
                      if (_recommendation.isNotEmpty ||
                          _isLoadingRecommendation)
                        const SizedBox(height: 16),
                      if (_isLoadingRecommendation)
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: const Color(0xFF16A34A), // Green 600
                                ),
                              ),
                              const SizedBox(width: 12),
                              Text(
                                "Mengambil rekomendasi...",
                                style: TextStyle(
                                  color: Colors.grey[700],
                                  fontSize: 14,
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (_recommendation.isNotEmpty &&
                          !_isLoadingRecommendation)
                        ElevatedButton.icon(
                          onPressed: _showResultDialog,
                          icon: const Icon(Icons.info_outline, size: 20),
                          label: const Text(
                            "Lihat Rekomendasi Lengkap",
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor:
                                const Color(0xFF16A34A), // Green 600
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 14,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            elevation: 0,
                          ),
                        ),
                    ],
                  ),
                ),
              ),

            const SizedBox(height: 32),

            // Action Buttons
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _isLoading
                          ? null
                          : () => pickImage(ImageSource.camera),
                      icon: const Icon(Icons.camera_alt, size: 24),
                      label: const Text(
                        "Kamera",
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF16A34A), // Green 600
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: Colors.grey[300],
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        elevation: 0,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _isLoading
                          ? null
                          : () => pickImage(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library, size: 24),
                      label: const Text(
                        "Galeri",
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF15803D), // Green 700
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: Colors.grey[300],
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        elevation: 0,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            if (_isLoading)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF16A34A).withOpacity(0.1),
                        blurRadius: 15,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      CircularProgressIndicator(
                        strokeWidth: 3,
                        color: const Color(0xFF16A34A), // Green 600
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        "Menganalisis gambar...",
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFF166534), // Green 800
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}
