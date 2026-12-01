import 'package:flutter_test/flutter_test.dart';
import 'package:si_paket/services/api_service.dart';

void main() {
  group('parseStatusKetersediaan', () {
    test('parses boolean, numeric, and textual active states', () {
      expect(ApiService.parseStatusKetersediaan(true), isTrue);
      expect(ApiService.parseStatusKetersediaan(1), isTrue);
      expect(ApiService.parseStatusKetersediaan('true'), isTrue);
      expect(ApiService.parseStatusKetersediaan('Tersedia'), isTrue);
    });

    test('parses boolean, numeric, and textual inactive states', () {
      expect(ApiService.parseStatusKetersediaan(false), isFalse);
      expect(ApiService.parseStatusKetersediaan(0), isFalse);
      expect(ApiService.parseStatusKetersediaan('false'), isFalse);
      expect(ApiService.parseStatusKetersediaan('Tidak Aktif'), isFalse);
    });

    test('returns null for an unrecognized status', () {
      expect(ApiService.parseStatusKetersediaan(null), isNull);
      expect(ApiService.parseStatusKetersediaan('unknown'), isNull);
    });
  });

  group('buildTransitPayload', () {
    test('includes API and backend DTO field names', () {
      final payload = ApiService.buildTransitPayload(
        status: 'Dalam Perjalanan',
        lokasiUpdate: 'DC Cakung',
        deskripsiStatus: 'Paket tiba di DC Cakung',
      );

      expect(payload['status'], 'Dalam Perjalanan');
      expect(payload['statusTerkini'], 'Dalam Perjalanan');
      expect(payload['lokasi_update'], 'DC Cakung');
      expect(payload['posTerkini'], 'DC Cakung');
      expect(payload['lokasiUpdate'], 'DC Cakung');
      expect(payload['deskripsi_status'], 'Paket tiba di DC Cakung');
      expect(payload['deskripsiStatus'], 'Paket tiba di DC Cakung');
    });

    test('rejects empty required transit fields', () {
      expect(
        () => ApiService.buildTransitPayload(
          status: 'Dalam Perjalanan',
          lokasiUpdate: ' ',
          deskripsiStatus: 'Keterangan',
        ),
        throwsArgumentError,
      );
    });
  });

  group('buildKetersediaanPayload', () {
    test('includes API and backend DTO field names as booleans', () {
      expect(ApiService.buildKetersediaanPayload(true), {
        'status_ketersediaan': true,
        'statusKetersediaan': true,
      });
      expect(ApiService.buildKetersediaanPayload(false), {
        'status_ketersediaan': false,
        'statusKetersediaan': false,
      });
    });
  });

  group('buildKurirLokasiPayload', () {
    test('includes API and backend DTO field names', () {
      expect(
        ApiService.buildKurirLokasiPayload(
          lokasiUpdate: '  Jalan Veteran  ',
          deskripsiStatus: '  Kurir sedang berada di Jalan Veteran  ',
        ),
        {
          'lokasi_update': 'Jalan Veteran',
          'lokasiUpdate': 'Jalan Veteran',
          'deskripsi_status': 'Kurir sedang berada di Jalan Veteran',
          'deskripsiStatus': 'Kurir sedang berada di Jalan Veteran',
        },
      );
    });

    test('rejects empty location or status description', () {
      expect(
        () => ApiService.buildKurirLokasiPayload(
          lokasiUpdate: ' ',
          deskripsiStatus: 'Keterangan',
        ),
        throwsArgumentError,
      );
    });
  });

  group('parsePaketSayaResponse', () {
    test('accepts a direct list from the backend', () {
      final packages = [
        {'noResi': 'RESI-123'},
      ];

      expect(ApiService.parsePaketSayaResponse(packages), packages);
    });

    test('accepts a list wrapped in data', () {
      final packages = [
        {'noResi': 'RESI-123'},
      ];

      expect(ApiService.parsePaketSayaResponse({'data': packages}), packages);
    });

    test(
      'rejects unexpected response shapes instead of showing an empty list',
      () {
        expect(
          () => ApiService.parsePaketSayaResponse({'message': 'failed'}),
          throwsFormatException,
        );
      },
    );
  });

  group('customer package receipt status', () {
    test('only delivered packages await customer confirmation', () {
      expect(ApiService.isPaketMenungguKonfirmasiPelanggan('Terkirim'), isTrue);
      expect(
        ApiService.isPaketMenungguKonfirmasiPelanggan(' Menunggu Konfirmasi '),
        isTrue,
      );
      expect(
        ApiService.isPaketMenungguKonfirmasiPelanggan(
          'Menunggu Konfirmasi Pelanggan',
        ),
        isTrue,
      );
      expect(
        ApiService.isPaketMenungguKonfirmasiPelanggan('Dalam Perjalanan'),
        isFalse,
      );
      expect(
        ApiService.isPaketMenungguKonfirmasiPelanggan('Diterima Pelanggan'),
        isFalse,
      );
    });

    test('recognizes confirmed receipt statuses', () {
      expect(
        ApiService.isPaketSudahDikonfirmasiPelanggan('Diterima Pelanggan'),
        isTrue,
      );
      expect(
        ApiService.isPaketSudahDikonfirmasiPelanggan(
          'Paket telah diterima pelanggan',
        ),
        isTrue,
      );
      expect(ApiService.isPaketSudahDikonfirmasiPelanggan('Terkirim'), isFalse);
    });
  });
}
