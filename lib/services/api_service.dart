import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class ApiService {
  static const String baseUrl = 'https://si-paket.onrender.com/api';

  static bool? parseStatusKetersediaan(dynamic value) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is! String) return null;

    switch (value.trim().toLowerCase().replaceAll('_', ' ')) {
      case 'true':
      case '1':
      case 'tersedia':
      case 'aktif':
      case 'on':
      case 'available':
        return true;
      case 'false':
      case '0':
      case 'tidak tersedia':
      case 'tidak aktif':
      case 'nonaktif':
      case 'off':
      case 'unavailable':
      case 'sibuk':
        return false;
      default:
        return null;
    }
  }

  static Map<String, bool> buildKetersediaanPayload(bool statusKetersediaan) =>
      {
        'status_ketersediaan': statusKetersediaan,
        'statusKetersediaan': statusKetersediaan,
      };

  // --- TOKEN & SESSION STORAGE ---
  static Future<void> saveSession({
    required String token,
    required String role,
    required String email,
    int? userId,
    String? namaLengkap,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('jwt_token', token);
    await prefs.setString('user_role', role);
    await prefs.setString('user_email', email);
    if (userId != null) {
      await prefs.setInt('user_id', userId);
    }
    if (namaLengkap != null) {
      await prefs.setString('user_nama', namaLengkap);
    }
  }

  static Future<String?> getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('jwt_token');
  }

  static Future<int?> getUserId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt('user_id');
  }

  static Future<String?> getRole() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('user_role');
  }

  static Future<String?> getNama() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('user_nama');
  }

  static Future<void> clearSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
  }

  static Future<Map<String, String>> _authHeaders() async {
    final token = await getToken();
    return {
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  static dynamic _parseResponse(http.Response response) {
    final body = response.body.isNotEmpty ? jsonDecode(response.body) : {};
    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (body is Map && body['success'] == false) {
        throw Exception(body['message'] ?? 'Permintaan ditolak server');
      }
      return body;
    }
    final errorMsg = (body is Map && body['message'] != null)
        ? body['message']
        : (body is Map && body['error'] != null)
        ? body['error']
        : 'Terjadi kesalahan (${response.statusCode})';
    throw Exception(errorMsg);
  }

  // 1. AUTENTIKASI & MANAJEMEN PENGGUNA

  static Future<Map<String, dynamic>> register({
    required String email,
    required String password,
    required String role,
    required String namaLengkap,
    String? noTelp,
    String? lokasiPos,
    String? platKendaraan,
  }) async {
    final payload = <String, dynamic>{
      'namaLengkap': namaLengkap,
      'nama_lengkap': namaLengkap,
      'email': email,
      'password': password,
      'role': role,
      if (noTelp != null && noTelp.isNotEmpty) ...{
        'noTelp': noTelp,
        'no_telp': noTelp,
      },
      if (lokasiPos != null && lokasiPos.isNotEmpty) ...{
        'lokasiPos': lokasiPos,
        'lokasi_pos': lokasiPos,
      },
      if (platKendaraan != null && platKendaraan.isNotEmpty) ...{
        'platKendaraan': platKendaraan,
        'plat_kendaraan': platKendaraan,
      },
    };

    final res = await http.post(
      Uri.parse('$baseUrl/auth/register'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(payload),
    );
    final data = _parseResponse(res) as Map<String, dynamic>;
    await _saveAuthResponse(data, email);
    return data;
  }

  static Future<Map<String, dynamic>> login({
    required String email,
    required String password,
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/auth/login'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email, 'password': password}),
    );
    final data = _parseResponse(res) as Map<String, dynamic>;
    await _saveAuthResponse(data, email);
    return data;
  }

  static Future<void> _saveAuthResponse(
    Map<String, dynamic> raw,
    String fallbackEmail,
  ) async {
    final inner = (raw['data'] is Map<String, dynamic>)
        ? raw['data'] as Map<String, dynamic>
        : raw;
    final userObj = (inner['user'] is Map<String, dynamic>)
        ? inner['user'] as Map<String, dynamic>
        : inner;

    final token = (inner['token'] ?? raw['token'] ?? '').toString();
    final role = (userObj['role'] ?? inner['role'] ?? '').toString();
    final nama =
        (userObj['namaLengkap'] ?? userObj['nama_lengkap'] ?? fallbackEmail)
            .toString();
    final rawId =
        userObj['idPengguna'] ?? userObj['id_pengguna'] ?? userObj['userId'];
    final userId = int.tryParse(rawId?.toString() ?? '');

    if (token.isNotEmpty) {
      await saveSession(
        token: token,
        role: role,
        email: (userObj['email'] ?? fallbackEmail).toString(),
        userId: userId,
        namaLengkap: nama,
      );
    }
  }

  static Future<void> logout() async {
    try {
      final headers = await _authHeaders();
      await http.post(Uri.parse('$baseUrl/auth/logout'), headers: headers);
    } finally {
      await clearSession();
    }
  }

  static Future<Map<String, dynamic>> getUserProfile() async {
    final headers = await _authHeaders();
    final res = await http.get(
      Uri.parse('$baseUrl/users/profile'),
      headers: headers,
    );
    return _parseResponse(res) as Map<String, dynamic>;
  }

  // 2. LAYANAN PAKET & PEMESANAN

  static Future<Map<String, dynamic>> cekOngkir({
    required String alamatAsal,
    required String alamatTujuan,
    required double beratKg,
    required String jenisPaket,
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/paket/cek-ongkir'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'alamatAsal': alamatAsal,
        'alamat_asal': alamatAsal,
        'alamatTujuan': alamatTujuan,
        'alamat_tujuan': alamatTujuan,
        'beratKg': beratKg,
        'berat_kg': beratKg,
        'jenisPaket': jenisPaket,
        'jenis_paket': jenisPaket,
      }),
    );
    return _parseResponse(res) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> buatPaketUser({
    required String namaPenerima,
    required String alamatAsal,
    required String alamatTujuan,
    required double beratKg,
    required String jenisPaket,
  }) async {
    final headers = await _authHeaders();
    final res = await http.post(
      Uri.parse('$baseUrl/paket'),
      headers: headers,
      body: jsonEncode({
        'namaPenerima': namaPenerima,
        'nama_penerima': namaPenerima,
        'alamatAsal': alamatAsal,
        'alamat_asal': alamatAsal,
        'alamatTujuan': alamatTujuan,
        'alamat_tujuan': alamatTujuan,
        'beratKg': beratKg,
        'berat_kg': beratKg,
        'jenisPaket': jenisPaket,
        'jenis_paket': jenisPaket,
      }),
    );
    return _parseResponse(res) as Map<String, dynamic>;
  }

  static Future<List<dynamic>> getPaketSaya({String? status}) async {
    final headers = await _authHeaders();
    final uri = Uri.parse('$baseUrl/paket/saya').replace(
      queryParameters: {
        if (status != null && status.isNotEmpty) 'status': status,
      },
    );
    final res = await http.get(uri, headers: headers);
    return parsePaketSayaResponse(_parseResponse(res));
  }

  static List<dynamic> parsePaketSayaResponse(dynamic response) {
    if (response is List) return response;
    if (response is Map && response['data'] is List) {
      return response['data'] as List<dynamic>;
    }
    throw const FormatException('Format respons daftar paket tidak valid');
  }

  static bool isPaketMenungguKonfirmasiPelanggan(dynamic status) {
    final normalizedStatus = (status ?? '').toString().trim().toLowerCase();
    return normalizedStatus == 'terkirim' ||
        normalizedStatus == 'menunggu konfirmasi' ||
        normalizedStatus == 'menunggu konfirmasi pelanggan' ||
        normalizedStatus == 'telah diantar (menunggu konfirmasi user)';
  }

  static bool isPaketSudahDikonfirmasiPelanggan(dynamic status) {
    final normalizedStatus = (status ?? '').toString().trim().toLowerCase();
    return normalizedStatus == 'diterima pelanggan' ||
        normalizedStatus == 'paket telah diterima pelanggan';
  }

  static Future<Map<String, dynamic>> konfirmasiPaketDiterima(
    String noResi,
  ) async {
    final headers = await _authHeaders();
    final res = await http.patch(
      Uri.parse(
        '$baseUrl/paket/${Uri.encodeComponent(noResi)}/konfirmasi-terima',
      ),
      headers: headers,
    );
    return _parseResponse(res) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> getDetailPaket(String noResi) async {
    final headers = await _authHeaders();
    final res = await http.get(
      Uri.parse('$baseUrl/paket/$noResi'),
      headers: headers,
    );
    return _parseResponse(res) as Map<String, dynamic>;
  }

  // 3. OPERASIONAL GUDANG

  static Future<List<dynamic>> getGudangPaket({
    String? status,
    String? jenisPaket,
  }) async {
    final headers = await _authHeaders();
    final uri = Uri.parse('$baseUrl/gudang/paket').replace(
      queryParameters: {
        if (status != null && status.isNotEmpty) 'status': status,
        if (jenisPaket != null && jenisPaket.isNotEmpty)
          'jenis_paket': jenisPaket,
      },
    );
    final res = await http.get(uri, headers: headers);

    if (res.statusCode == 401) {
      throw Exception('Token expired atau tidak valid');
    } else if (res.statusCode == 403) {
      throw Exception('Role PetugasGudang diperlukan');
    }

    final data = _parseResponse(res);
    if (data is List) {
      return data;
    } else if (data is Map && data['data'] is List) {
      return data['data'] as List;
    }
    return [];
  }

  static Future<Map<String, dynamic>> buatPaketGudang({
    required int idPengguna,
    required String namaPenerima,
    required String alamatAsal,
    required String alamatTujuan,
    required double beratKg,
    required String jenisPaket,
    int? idKurir,
  }) async {
    final headers = await _authHeaders();
    final res = await http.post(
      Uri.parse('$baseUrl/gudang/paket'),
      headers: headers,
      body: jsonEncode({
        'idPengguna': idPengguna,
        'id_pengguna': idPengguna,
        'namaPenerima': namaPenerima,
        'nama_penerima': namaPenerima,
        'alamatAsal': alamatAsal,
        'alamat_asal': alamatAsal,
        'alamatTujuan': alamatTujuan,
        'alamat_tujuan': alamatTujuan,
        'beratKg': beratKg,
        'berat_kg': beratKg,
        'jenisPaket': jenisPaket,
        'jenis_paket': jenisPaket,
        if (idKurir != null) ...{'idKurir': idKurir, 'id_kurir': idKurir},
      }),
    );
    // ignore: avoid_print
    print('BUAT PAKET GUDANG [${res.statusCode}]: ${res.body}');
    return _parseResponse(res) as Map<String, dynamic>;
  }

  static Map<String, String> buildTransitPayload({
    required String status,
    required String lokasiUpdate,
    required String deskripsiStatus,
  }) {
    final normalizedStatus = status.trim();
    final normalizedLokasi = lokasiUpdate.trim();
    final normalizedDeskripsi = deskripsiStatus.trim();
    if (normalizedStatus.isEmpty ||
        normalizedLokasi.isEmpty ||
        normalizedDeskripsi.isEmpty) {
      throw ArgumentError('Status, lokasi, dan deskripsi transit wajib diisi');
    }

    return {
      'status': normalizedStatus,
      'statusTerkini': normalizedStatus,
      'lokasi_update': normalizedLokasi,
      'posTerkini': normalizedLokasi,
      'lokasiUpdate': normalizedLokasi,
      'deskripsi_status': normalizedDeskripsi,
      'deskripsiStatus': normalizedDeskripsi,
    };
  }

  static Future<void> tambahTransit({
    required String noResi,
    required String lokasiUpdate,
    String status = 'Dalam Perjalanan',
    String? deskripsiStatus,
  }) async {
    final headers = await _authHeaders();
    final normalizedLokasi = lokasiUpdate.trim();
    final res = await http.patch(
      Uri.parse('$baseUrl/gudang/paket/$noResi/transit'),
      headers: headers,
      body: jsonEncode(
        buildTransitPayload(
          status: status,
          lokasiUpdate: normalizedLokasi,
          deskripsiStatus:
              deskripsiStatus ??
              'Paket tiba di titik transit $normalizedLokasi',
        ),
      ),
    );
    _parseResponse(res);
  }

  static Future<void> assignKurir({
    required String noResi,
    required int idKurir,
  }) async {
    final headers = await _authHeaders();
    final res = await http.patch(
      Uri.parse('$baseUrl/gudang/paket/$noResi/assign-kurir'),
      headers: headers,
      body: jsonEncode({'idKurir': idKurir}),
    );
    _parseResponse(res);
  }

  // 4. OPERASIONAL KURIR

  static Future<List<dynamic>> getDaftarKurir({bool? tersedia}) async {
    final headers = await _authHeaders();
    final uri = Uri.parse('$baseUrl/kurir').replace(
      queryParameters: {if (tersedia != null) 'tersedia': tersedia.toString()},
    );
    final res = await http.get(uri, headers: headers);
    final data = _parseResponse(res);
    return data is List ? data : (data['data'] as List? ?? []);
  }

  static Future<List<dynamic>> getTugasKurir({String? status}) async {
    final headers = await _authHeaders();
    final uri = Uri.parse('$baseUrl/kurir/tugas').replace(
      queryParameters: {
        if (status != null && status.isNotEmpty) 'status': status,
      },
    );
    final res = await http.get(uri, headers: headers);

    if (res.statusCode == 401) {
      throw Exception('Token expired atau tidak valid');
    } else if (res.statusCode == 403) {
      throw Exception('Role Kurir diperlukan');
    }

    final data = _parseResponse(res);
    if (data is List) {
      return data;
    } else if (data is Map && data['data'] is List) {
      return data['data'] as List;
    }
    return [];
  }

  static Map<String, String> buildKurirLokasiPayload({
    required String lokasiUpdate,
    required String deskripsiStatus,
  }) {
    final normalizedLokasi = lokasiUpdate.trim();
    final normalizedDeskripsi = deskripsiStatus.trim();
    if (normalizedLokasi.isEmpty || normalizedDeskripsi.isEmpty) {
      throw ArgumentError('Lokasi dan deskripsi status wajib diisi');
    }

    return {
      'lokasi_update': normalizedLokasi,
      'lokasiUpdate': normalizedLokasi,
      'deskripsi_status': normalizedDeskripsi,
      'deskripsiStatus': normalizedDeskripsi,
    };
  }

  static Future<void> kurirTerimaPaket(
    String noResi, {
    String lokasiUpdate = 'Gudang Asal',
  }) async {
    final headers = await _authHeaders();
    final res = await http.patch(
      Uri.parse('$baseUrl/kurir/paket/$noResi/terima'),
      headers: headers,
      body: jsonEncode(
        buildKurirLokasiPayload(
          lokasiUpdate: lokasiUpdate,
          deskripsiStatus: 'Paket diambil oleh kurir',
        ),
      ),
    );
    _parseResponse(res);
  }

  static Future<void> kurirUpdateLokasi({
    required String noResi,
    required String lokasiUpdate,
    String? deskripsiStatus,
  }) async {
    final headers = await _authHeaders();
    final res = await http.post(
      Uri.parse('$baseUrl/kurir/paket/$noResi/lokasi'),
      headers: headers,
      body: jsonEncode(
        buildKurirLokasiPayload(
          lokasiUpdate: lokasiUpdate,
          deskripsiStatus:
              deskripsiStatus ?? 'Kurir sedang berada di $lokasiUpdate',
        ),
      ),
    );
    _parseResponse(res);
  }

  static Future<void> kurirSelesaiAntar(
    String noResi, {
    String lokasiUpdate = 'Alamat Penerima',
    String deskripsiStatus =
        'Paket telah diantar. Menunggu konfirmasi pelanggan.',
  }) async {
    final headers = await _authHeaders();
    final res = await http.patch(
      Uri.parse('$baseUrl/kurir/paket/$noResi/selesai'),
      headers: headers,
      body: jsonEncode(
        buildKurirLokasiPayload(
          lokasiUpdate: lokasiUpdate,
          deskripsiStatus: deskripsiStatus,
        ),
      ),
    );
    _parseResponse(res);
  }

  static Future<void> kurirUpdateKetersediaan(bool statusKetersediaan) async {
    final headers = await _authHeaders();
    final res = await http.patch(
      Uri.parse('$baseUrl/kurir/ketersediaan'),
      headers: headers,
      body: jsonEncode(buildKetersediaanPayload(statusKetersediaan)),
    );
    _parseResponse(res);
  }

  // 5. PELACAKAN RESI PUBLIK

  static Future<Map<String, dynamic>> trackPaketPublic(String noResi) async {
    final res = await http.get(Uri.parse('$baseUrl/tracking/$noResi'));
    return _parseResponse(res) as Map<String, dynamic>;
  }
}
