/// Metin alanlarının uzunluk sınırları. Telefon ve web formları buradan okur,
/// sunucu (`backend/src/app.ts`) aynı değerleri uygular.
abstract final class InputLimits {
  static const int email = 254;
  static const int password = 128;
  static const int personName = 80;
  static const int vehicleName = 60;
  static const int plate = 12;
  static const int phone = 20;
  static const int driverNote = 300;
  static const int station = 80;
  static const int title = 80;
  static const int notes = 500;
  static const int glovebox = 200;
  static const int gloveboxNotes = 2000;

  static const Map<String, int> all = <String, int>{
    'email': email,
    'password': password,
    'personName': personName,
    'vehicleName': vehicleName,
    'plate': plate,
    'phone': phone,
    'driverNote': driverNote,
    'station': station,
    'title': title,
    'notes': notes,
    'glovebox': glovebox,
    'gloveboxNotes': gloveboxNotes,
  };

  /// Bir hesaptaki kayıt sayısı (spec 20 §3).
  static const Map<String, int> records = <String, int>{
    'vehicles': 200,
    'drivers': 200,
    'fuelEntries': 20000,
    'expenses': 20000,
    'reminders': 1000,
  };
}
