import 'package:flutter/material.dart';
import 'package:daun_detector/pages/scan_page.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  // Format timestamp ke format yang diinginkan
  String _formatDate(Timestamp timestamp) {
    final date = timestamp.toDate();
    return DateFormat('dd MMM yyyy', 'id_ID').format(date);
  }

  String _formatTime(Timestamp timestamp) {
    final date = timestamp.toDate();
    return DateFormat('HH:mm').format(date);
  }

  // Dapatkan warna berdasarkan tipe penyakit
  Map<String, dynamic> _getStatusColor(String diseaseName) {
    if (diseaseName.toLowerCase() == 'sehat') {
      return {
        'color': const Color(0xFF16A34A),
        'bgColor': const Color(0xFFDCFCE7),
      };
    } else {
      return {
        'color': const Color(0xFFEA580C),
        'bgColor': const Color(0xFFFFEDD5),
      };
    }
  }

  // Mendapatkan status daun berdasarkan kondisi sensor
  String _getLeafStatus(double? temp, double? humidity, double? soilMoisture) {
    if (temp == null || humidity == null || soilMoisture == null) {
      return "Unknown";
    }

    // Logika sederhana untuk menentukan status daun
    // Sesuaikan dengan kriteria Anda
    if (temp >= 20 &&
        temp <= 30 &&
        humidity >= 40 &&
        humidity <= 70 &&
        soilMoisture >= 60 &&
        soilMoisture <= 90) {
      return "Sehat";
    } else {
      return "Perlu Perhatian";
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header dengan gradient
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      const Color(0xFF16A34A), // green-600
                      const Color(0xFF15803D), // green-700
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: const BorderRadius.only(
                    bottomLeft: Radius.circular(32),
                    bottomRight: Radius.circular(32),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.green.withOpacity(0.3),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    // Header Text & Icon
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              "Selamat Datang",
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            SizedBox(height: 4),
                            Text(
                              "Deteksi penyakit daun tembakau",
                              style: TextStyle(
                                color: Color(0xFFBBF7D0), // green-200
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.2),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: const Icon(
                            Icons.eco,
                            color: Colors.white,
                            size: 28,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    // Quick Scan Button
                    ElevatedButton.icon(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const ScanPage(),
                          ),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: const Color(0xFF15803D),
                        elevation: 8,
                        shadowColor: Colors.black26,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        minimumSize: const Size(double.infinity, 56),
                      ),
                      icon: const Icon(Icons.camera_alt, size: 20),
                      label: const Text(
                        "Scan Daun Sekarang",
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    )
                  ],
                ),
              ),

              const SizedBox(height: 20),

              // Kondisi Terbaru Section - StreamBuilder untuk data sensor real-time
              Padding(
                padding: const EdgeInsets.all(24),
                child: StreamBuilder<DocumentSnapshot>(
                  stream: FirebaseFirestore.instance
                      .collection('sensors')
                      .doc('esp8266_1')
                      .snapshots(),
                  builder: (context, snapshot) {
                    // Data default
                    double temperature = 0;
                    double humidity = 0;
                    double soilMoisture = 0;
                    String leafStatus = "Loading...";
                    bool isOnline = false;

                    if (snapshot.hasData && snapshot.data!.exists) {
                      final data =
                          snapshot.data!.data() as Map<String, dynamic>;
                      temperature = (data['temperature'] ?? 0).toDouble();
                      humidity = (data['humidity'] ?? 0).toDouble();
                      soilMoisture = (data['soil_percent'] ?? 0).toDouble();
                      leafStatus =
                          _getLeafStatus(temperature, humidity, soilMoisture);

                      // Cek status online/offline berdasarkan timestamp
                      if (data.containsKey('timestamp')) {
                        final timestamp = data['timestamp'];
                        final now =
                            DateTime.now().millisecondsSinceEpoch ~/ 1000;
                        final difference = now - (timestamp as int);
                        isOnline = difference <
                            300; // Online jika update < 300 detik (5 menit)
                      } else {
                        // Jika ada data, anggap online
                        isOnline = true;
                      }
                    }

                    return Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            const Color(0xFF16A34A), // green-600
                            const Color(0xFF15803D), // green-700
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.green.withOpacity(0.3),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                "Kondisi Terbaru",
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                              // Status indicator
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: isOnline
                                      ? Colors.white.withOpacity(0.2)
                                      : Colors.red.withOpacity(0.2),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 8,
                                      height: 8,
                                      decoration: BoxDecoration(
                                        color: isOnline
                                            ? Colors.white
                                            : Colors.red,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      isOnline ? "Online" : "Offline",
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),

                          // Grid 2x2 untuk kartu kondisi
                          Row(
                            children: [
                              Expanded(
                                child: _buildConditionCard(
                                  icon: Icons.thermostat,
                                  label: "Suhu\nUdara",
                                  value: snapshot.hasData &&
                                          snapshot.data!.exists
                                      ? "${temperature.toStringAsFixed(1)}°C"
                                      : "Loading...",
                                  color: const Color(0xFF16A34A),
                                  bgColor: Colors.white,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _buildConditionCard(
                                  icon: Icons.water_drop,
                                  label: "Kelembaban\nTanah",
                                  value: snapshot.hasData &&
                                          snapshot.data!.exists
                                      ? "${soilMoisture.toStringAsFixed(0)}%"
                                      : "Loading...",
                                  color: const Color(0xFF16A34A),
                                  bgColor: Colors.white,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: _buildConditionCard(
                                  icon: Icons.air,
                                  label: "Kelembaban\nUdara",
                                  value:
                                      snapshot.hasData && snapshot.data!.exists
                                          ? "${humidity.toStringAsFixed(0)}%"
                                          : "Loading...",
                                  color: const Color(0xFF16A34A),
                                  bgColor: Colors.white,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _buildConditionCard(
                                  icon: Icons.eco,
                                  label: "Status\nDaun",
                                  value:
                                      snapshot.hasData && snapshot.data!.exists
                                          ? leafStatus
                                          : "Loading...",
                                  color: const Color(0xFF16A34A),
                                  bgColor: Colors.white,
                                  isStatus: true,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),

              const SizedBox(height: 24),

              // Recent Scans Section - Firebase Stream
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          "Riwayat Scan Terakhir",
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1F2937),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () {
                            // Navigate to full history page
                          },
                          icon: const Text(
                            "Lihat Semua",
                            style: TextStyle(
                              color: Color(0xFF16A34A),
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          label: const Icon(
                            Icons.arrow_forward,
                            size: 16,
                            color: Color(0xFF16A34A),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    // StreamBuilder untuk data real-time dari Firebase
                    StreamBuilder<QuerySnapshot>(
                      stream: FirebaseFirestore.instance
                          .collection('scan_history')
                          .orderBy('createdAt', descending: true)
                          .limit(3)
                          .snapshots(),
                      builder: (context, snapshot) {
                        if (snapshot.hasError) {
                          return Center(
                            child: Text('Error: ${snapshot.error}'),
                          );
                        }

                        if (snapshot.connectionState ==
                            ConnectionState.waiting) {
                          return const Center(
                            child: Padding(
                              padding: EdgeInsets.all(20.0),
                              child: CircularProgressIndicator(
                                color: Color(0xFF16A34A),
                              ),
                            ),
                          );
                        }

                        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                          return Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: const Color(0xFFF3F4F6),
                                width: 1,
                              ),
                            ),
                            child: const Center(
                              child: Text(
                                'Belum ada riwayat scan',
                                style: TextStyle(
                                  color: Color(0xFF6B7280),
                                  fontSize: 14,
                                ),
                              ),
                            ),
                          );
                        }

                        // Tampilkan data
                        return Column(
                          children: snapshot.data!.docs.map((doc) {
                            final data = doc.data() as Map<String, dynamic>;
                            final diseaseName =
                                data['diseaseName'] ?? 'Unknown';
                            final timestamp = data['createdAt'] as Timestamp?;
                            final statusColors = _getStatusColor(diseaseName);

                            return Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: _buildHistoryItem(
                                status: diseaseName,
                                date: timestamp != null
                                    ? _formatDate(timestamp)
                                    : '-',
                                time: timestamp != null
                                    ? _formatTime(timestamp)
                                    : '-',
                                color: statusColors['color'],
                                bgColor: statusColors['bgColor'],
                              ),
                            );
                          }).toList(),
                        );
                      },
                    ),
                  ],
                ),
              ),

              // Tips Section
              Padding(
                padding: const EdgeInsets.all(24),
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        const Color(0xFFF0FDF4), // green-50
                        const Color(0xFFDCFCE7), // green-100
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: const Color(0xFFBBF7D0), // green-200
                      width: 1,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Text(
                            "💡",
                            style: TextStyle(fontSize: 20),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            "Tips Scanning",
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                              color: Colors.green[800],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        "Pastikan pencahayaan cukup dan fokus kamera pada daun untuk hasil deteksi yang akurat.",
                        style: TextStyle(
                          color: Colors.green[700],
                          fontSize: 14,
                          height: 1.5,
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
      ),
    );
  }

  Widget _buildConditionCard({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
    required Color bgColor,
    bool isStatus = false,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFFE5E7EB),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: Colors.black87, size: 28),
          const SizedBox(height: 12),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: Color(0xFF6B7280),
              height: 1.3,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: isStatus ? color : const Color(0xFF1F2937),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryItem({
    required String status,
    required String date,
    required String time,
    required Color color,
    required Color bgColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFFF3F4F6),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(Icons.eco, color: color, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  status,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                    color: Color(0xFF1F2937),
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(
                      Icons.access_time,
                      size: 12,
                      color: Color(0xFF9CA3AF),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      "$date • $time",
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF6B7280),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Icon(
            Icons.arrow_forward_ios,
            size: 16,
            color: Color(0xFF9CA3AF),
          ),
        ],
      ),
    );
  }
}
