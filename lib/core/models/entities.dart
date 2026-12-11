enum BookingStatus { reserved, checkedIn, checkedOut, cancelled }

enum PaymentStatus { unpaid, partial, paid, refunded }

enum RoomStatus { clean, dirty, maintenance }

class RoomType {
  final String id;
  final String name;
  final double price;
  final String? description;

  const RoomType({
    required this.id,
    required this.name,
    required this.price,
    this.description,
  });
}

class Room {
  final String id;
  final String name;
  final int capacity;
  final RoomStatus status;
  final int sortOrder;
  final DateTime? updatedAt;
  final RoomType? type; // New
  final bool isCaravan;
  final String? licensePlate;

  const Room({
    required this.id,
    required this.name,
    required this.capacity,
    required this.status,
    this.sortOrder = 0,
    this.updatedAt,
    this.type,
    this.isCaravan = false,
    this.licensePlate,
  });

  Room copyWith({
    String? name,
    int? capacity,
    RoomStatus? status,
    int? sortOrder,
    DateTime? updatedAt,
    RoomType? type,
    bool? isCaravan,
    String? licensePlate,
  }) {
    return Room(
      id: id,
      name: name ?? this.name,
      capacity: capacity ?? this.capacity,
      status: status ?? this.status,
      sortOrder: sortOrder ?? this.sortOrder,
      updatedAt: updatedAt ?? this.updatedAt,
      type: type ?? this.type,
      isCaravan: isCaravan ?? this.isCaravan,
      licensePlate: licensePlate ?? this.licensePlate,
    );
  }
}

class Guest {
  const Guest({
    required this.id,
    required this.name,
    required this.languageCode,
    this.email,
    this.phone,
    this.visitCount = 0,
    this.totalSpent = 0.0,
    this.isBanned = false,
    this.notes,
    this.identityNo,
    this.birthDate,
    this.gender,
    this.updatedAt,
  });

  final String id;
  final String name;
  final String languageCode;
  final String? email;
  final String? phone;
  final int visitCount;
  final double totalSpent;
  final bool isBanned;
  final String? notes; // New
  final String? identityNo; // New v12
  final DateTime? birthDate; // New v14
  final String? gender; // New v14
  final DateTime? updatedAt;

  Guest copyWith({
    String? id,
    String? name,
    String? languageCode,
    String? email,
    String? phone,
    int? visitCount,
    double? totalSpent,
    bool? isBanned,
    String? notes,
    String? identityNo,
    DateTime? birthDate,
    String? gender,
    DateTime? updatedAt,
  }) {
    return Guest(
      id: id ?? this.id,
      name: name ?? this.name,
      languageCode: languageCode ?? this.languageCode,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      visitCount: visitCount ?? this.visitCount,
      totalSpent: totalSpent ?? this.totalSpent,
      isBanned: isBanned ?? this.isBanned,
      notes: notes ?? this.notes,
      identityNo: identityNo ?? this.identityNo,
      birthDate: birthDate ?? this.birthDate,
      gender: gender ?? this.gender,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

class Booking {
  const Booking({
    required this.id,
    required this.room,
    required this.guest,
    required this.checkIn,
    required this.checkOut,
    this.status = BookingStatus.reserved,
    this.paymentStatus = PaymentStatus.unpaid,
    this.priceTotal = 0.0,
    this.source = 'direct',
    this.isHourly = false,
    this.notes,
    this.updatedAt,
    this.odometerStart,
    this.odometerEnd,
    this.fuelLevel,
    this.fuelLevelReturn,
    this.depositAmount,
    this.deliveryLocation,
    this.returnLocation,
    this.holdUntil,
    this.paymentDueAt,
  });

  final String id;
  final Room room;
  final Guest guest;
  final DateTime checkIn;
  final DateTime checkOut;
  final BookingStatus status;
  final PaymentStatus paymentStatus;
  final double? priceTotal;
  final String source; // direct, airbnb, etc.
  final bool isHourly;
  final String? notes;
  final DateTime? updatedAt;
  final double? odometerStart;
  final double? odometerEnd;
  final String? fuelLevel;
  final String? fuelLevelReturn;
  final double? depositAmount;
  final String? deliveryLocation;
  final String? returnLocation;
  final DateTime? holdUntil;
  final DateTime? paymentDueAt;

  Booking copyWith({
    String? id,
    Room? room,
    Guest? guest,
    DateTime? checkIn,
    DateTime? checkOut,
    BookingStatus? status,
    PaymentStatus? paymentStatus,
    double? priceTotal,
    String? source,
    bool? isHourly,
    String? notes,
    DateTime? updatedAt,
    double? odometerStart,
    double? odometerEnd,
    String? fuelLevel,
    String? fuelLevelReturn,
    double? depositAmount,
    String? deliveryLocation,
    String? returnLocation,
    DateTime? holdUntil,
    DateTime? paymentDueAt,
    bool clearHold = false,
    bool clearPaymentDue = false,
  }) {
    return Booking(
      id: id ?? this.id,
      room: room ?? this.room,
      guest: guest ?? this.guest,
      checkIn: checkIn ?? this.checkIn,
      checkOut: checkOut ?? this.checkOut,
      status: status ?? this.status,
      paymentStatus: paymentStatus ?? this.paymentStatus,
      priceTotal: priceTotal ?? this.priceTotal,
      source: source ?? this.source,
      isHourly: isHourly ?? this.isHourly,
      notes: notes ?? this.notes,
      updatedAt: updatedAt ?? this.updatedAt,
      odometerStart: odometerStart ?? this.odometerStart,
      odometerEnd: odometerEnd ?? this.odometerEnd,
      fuelLevel: fuelLevel ?? this.fuelLevel,
      fuelLevelReturn: fuelLevelReturn ?? this.fuelLevelReturn,
      depositAmount: depositAmount ?? this.depositAmount,
      deliveryLocation: deliveryLocation ?? this.deliveryLocation,
      returnLocation: returnLocation ?? this.returnLocation,
      holdUntil: clearHold ? null : holdUntil ?? this.holdUntil,
      paymentDueAt: clearPaymentDue ? null : paymentDueAt ?? this.paymentDueAt,
    );
  }
}

class Payment {
  final String id;
  final String bookingId;
  final double amount;
  final DateTime date;
  final String method; // cash, card
  final String type; // payment, deposit
  final String? notes;
  final DateTime? updatedAt;

  const Payment({
    required this.id,
    required this.bookingId,
    required this.amount,
    required this.date,
    required this.method,
    required this.type,
    this.notes,
    this.updatedAt,
  });
}

class DashboardSummary {
  const DashboardSummary({
    required this.todayCheckIns,
    required this.todayCheckOuts,
    required this.occupancy,
    required this.upcoming,
  });

  final List<Booking> todayCheckIns;
  final List<Booking> todayCheckOuts;
  final double occupancy;
  final List<Booking> upcoming;
}

class MessageTemplate {
  const MessageTemplate({
    required this.id,
    this.code = '',
    required this.language,
    required this.title,
    required this.body,
    this.isCustom = false,
  });

  final String id;
  final String code;
  final String language;
  final String title;
  final String body;
  final bool isCustom;
}

class MessageLogEntry {
  const MessageLogEntry({
    required this.id,
    required this.receiver,
    required this.languageCode,
    required this.preview,
    required this.sentAt,
  });

  final String id;
  final String receiver;
  final String languageCode;
  final String preview;
  final DateTime sentAt;
}

class GuestDocument {
  const GuestDocument({
    required this.id,
    required this.guestId,
    required this.filePath,
    this.description,
    required this.createdAt,
  });

  final String id;
  final String guestId;
  final String filePath;
  final String? description;
  final DateTime createdAt;
}

class ReportSummary {
  const ReportSummary({
    required this.totalBookings,
    required this.totalRevenue,
    required this.occupancySeries,
    required this.topGuests,
    required this.monthlyRevenue,
    required this.bookingSources,
    required this.revenueByRoomType,
    required this.averageLengthOfStay,
    required this.adr,
    required this.revPar,
    required this.repeatGuestRatio,
    required this.channelRevenue,
    required this.roomServiceTotal,
    required this.topSellingItems,
    required this.housekeepingStatusCounts,
    required this.messagesSentCount,
    required this.distanceTraveledTotal,
    required this.fuelLevelReturnDistribution,
  });

  final int totalBookings;
  final double totalRevenue;
  final List<double> occupancySeries;
  final List<Guest> topGuests;
  final Map<String, double> monthlyRevenue;
  final Map<String, int> bookingSources;
  final Map<String, double> revenueByRoomType;
  final double averageLengthOfStay;
  final double adr;
  final double revPar;
  final double repeatGuestRatio;
  final Map<String, double> channelRevenue;
  final double roomServiceTotal;
  final Map<String, int> topSellingItems;
  final Map<String, int> housekeepingStatusCounts;
  final int messagesSentCount;
  final double distanceTraveledTotal;
  final Map<String, int> fuelLevelReturnDistribution;
}

extension PlanTypeLabel on PlanType {
  String get label => switch (this) {
        PlanType.free => 'Free',
        PlanType.premium => 'Premium',
        PlanType.premiumPlus => 'Premium+',
      };
}

enum PlanType { free, premium, premiumPlus }

class UserProfile {
  const UserProfile({
    required this.hotelId,
    required this.email,
    required this.displayName,
    required this.hotelName,
    required this.languageCode,
    required this.plan,
    this.currency = 'EUR',
    this.checkInHour = '14:00',
    this.checkOutHour = '11:00',
    this.defaultRoomPrice = 0.0,
    this.logoUrl, // New v10
  });

  final String hotelId;
  final String email;
  final String displayName;
  final String hotelName;
  final String languageCode;
  final PlanType plan;
  final String currency;
  final String checkInHour;
  final String checkOutHour;
  final double defaultRoomPrice;
  final String? logoUrl; // New v10

  UserProfile copyWith({
    String? hotelId,
    String? email,
    String? displayName,
    String? hotelName,
    String? languageCode,
    PlanType? plan,
    String? currency,
    String? checkInHour,
    String? checkOutHour,
    double? defaultRoomPrice,
    String? logoUrl, // New v10
  }) {
    return UserProfile(
      hotelId: hotelId ?? this.hotelId,
      email: email ?? this.email,
      displayName: displayName ?? this.displayName,
      hotelName: hotelName ?? this.hotelName,
      languageCode: languageCode ?? this.languageCode,
      plan: plan ?? this.plan,
      currency: currency ?? this.currency,
      checkInHour: checkInHour ?? this.checkInHour,
      checkOutHour: checkOutHour ?? this.checkOutHour,
      defaultRoomPrice: defaultRoomPrice ?? this.defaultRoomPrice,
      logoUrl: logoUrl ?? this.logoUrl, // New v10
    );
  }
}

class Hotel {
  final String id;
  final String name;
  final String currency;
  final String languageCode;
  final String checkInHour; // "14:00"
  final String checkOutHour; // "11:00"
  final double defaultRoomPrice;
  final String? logoUrl; // New v10
  final DateTime? updatedAt;

  const Hotel({
    required this.id,
    required this.name,
    required this.currency,
    required this.languageCode,
    this.checkInHour = '14:00',
    this.checkOutHour = '11:00',
    this.defaultRoomPrice = 0.0,
    this.logoUrl, // New v10
    this.updatedAt,
  });

  Hotel copyWith({
    String? id,
    String? name,
    String? currency,
    String? languageCode,
    String? checkInHour,
    String? checkOutHour,
    double? defaultRoomPrice,
    String? logoUrl, // New v10
    DateTime? updatedAt,
  }) {
    return Hotel(
      id: id ?? this.id,
      name: name ?? this.name,
      currency: currency ?? this.currency,
      languageCode: languageCode ?? this.languageCode,
      checkInHour: checkInHour ?? this.checkInHour,
      checkOutHour: checkOutHour ?? this.checkOutHour,
      defaultRoomPrice: defaultRoomPrice ?? this.defaultRoomPrice,
      logoUrl: logoUrl ?? this.logoUrl, // New v10
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

class Expense {
  final String id;
  final String description;
  final double amount;
  final DateTime date;
  final String category;

  const Expense({
    required this.id,
    required this.description,
    required this.amount,
    required this.date,
    required this.category,
  });

  bool get isIncome => category.toLowerCase().startsWith('income:');
}

class CurrencyOption {
  final String code;
  final String symbol;

  const CurrencyOption(this.code, this.symbol);
}

/// Currencies a business can price in. Order: the app's main markets first,
/// then the rest alphabetically by code.
const supportedCurrencies = <CurrencyOption>[
  CurrencyOption('TRY', '₺'),
  CurrencyOption('EUR', '€'),
  CurrencyOption('USD', r'$'),
  CurrencyOption('GBP', '£'),
  CurrencyOption('UAH', '₴'),
  CurrencyOption('RUB', '₽'),
  CurrencyOption('MYR', 'RM'),
  CurrencyOption('MXN', r'MX$'),
  CurrencyOption('AED', 'AED'),
  CurrencyOption('AUD', r'A$'),
  CurrencyOption('AZN', '₼'),
  CurrencyOption('BRL', r'R$'),
  CurrencyOption('CAD', r'CA$'),
  CurrencyOption('CHF', 'CHF'),
  CurrencyOption('CZK', 'Kč'),
  CurrencyOption('DKK', 'kr'),
  CurrencyOption('EGP', 'E£'),
  CurrencyOption('GEL', '₾'),
  CurrencyOption('HUF', 'Ft'),
  CurrencyOption('IDR', 'Rp'),
  CurrencyOption('INR', '₹'),
  CurrencyOption('JPY', '¥'),
  CurrencyOption('KZT', '₸'),
  CurrencyOption('NOK', 'kr'),
  CurrencyOption('PHP', '₱'),
  CurrencyOption('PLN', 'zł'),
  CurrencyOption('RON', 'lei'),
  CurrencyOption('SEK', 'kr'),
  CurrencyOption('THB', '฿'),
  CurrencyOption('VND', '₫'),
  CurrencyOption('ZAR', 'R'),
];

String getCurrencySymbol(String currencyCode) {
  for (final option in supportedCurrencies) {
    if (option.code == currencyCode) return option.symbol;
  }
  return currencyCode;
}

/// Symbol safe for the PDF fonts (Nunito / Helvetica). Symbols those fonts
/// may lack fall back to the ISO code so invoices never show empty boxes.
String getPdfCurrencySymbol(String currencyCode) {
  const pdfSafe = {'€', r'$', '£', '₺', '₽'};
  final symbol = getCurrencySymbol(currencyCode);
  if (pdfSafe.contains(symbol)) return symbol;
  if (RegExp(r'^[A-Za-z$£]+$').hasMatch(symbol)) return '$symbol ';
  return '$currencyCode ';
}

const _eurozoneCountries = {
  'AT', 'BE', 'BG', 'CY', 'DE', 'EE', 'ES', 'FI', 'FR', 'GR', 'HR', 'IE', //
  'IT', 'LT', 'LU', 'LV', 'MT', 'NL', 'PT', 'SI', 'SK', 'ME', 'XK',
};

const _countryCurrency = {
  'TR': 'TRY', 'US': 'USD', 'GB': 'GBP', 'UA': 'UAH', 'RU': 'RUB', //
  'MY': 'MYR', 'MX': 'MXN', 'AE': 'AED', 'AU': 'AUD', 'AZ': 'AZN',
  'BR': 'BRL', 'CA': 'CAD', 'CH': 'CHF', 'LI': 'CHF', 'CZ': 'CZK',
  'DK': 'DKK', 'EG': 'EGP', 'GE': 'GEL', 'HU': 'HUF', 'ID': 'IDR',
  'IN': 'INR', 'JP': 'JPY', 'KZ': 'KZT', 'NO': 'NOK', 'PH': 'PHP',
  'PL': 'PLN', 'RO': 'RON', 'SE': 'SEK', 'TH': 'THB', 'VN': 'VND',
  'ZA': 'ZAR',
};

/// Best default currency for a device region (e.g. `UA` -> `UAH`).
String defaultCurrencyForCountry(String? countryCode) {
  final country = countryCode?.toUpperCase();
  if (country == null || country.isEmpty) return 'EUR';
  if (_eurozoneCountries.contains(country)) return 'EUR';
  return _countryCurrency[country] ?? 'EUR';
}

class BookingChannel {
  final String id;
  final String name;
  final bool isDefault;

  const BookingChannel({
    required this.id,
    required this.name,
    this.isDefault = false,
  });
}

enum RoomServiceStatus { pending, preparing, delivered, cancelled }

class RoomServiceOrder {
  final String id;
  final String hotelId;
  final String roomId;
  final String itemName;
  final int quantity;
  final double price;
  final String? notes;
  final RoomServiceStatus status;
  final DateTime createdAt;

  const RoomServiceOrder({
    required this.id,
    required this.hotelId,
    required this.roomId,
    required this.itemName,
    required this.quantity,
    required this.price,
    this.notes,
    required this.status,
    required this.createdAt,
  });
}
