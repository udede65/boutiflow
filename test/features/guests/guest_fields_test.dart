import 'package:flutter_test/flutter_test.dart';
import 'package:roompilot_flutter/core/models/entities.dart';
import 'package:roompilot_flutter/features/guests/data/models/guest_model.dart';

void main() {
  group('Guest Model Birth Date and Gender Tests', () {
    test('Guest entity stores birthDate and gender correctly', () {
      final dob = DateTime(1990, 5, 15);
      final guest = Guest(
        id: 'test-guest-1',
        name: 'John Doe',
        languageCode: 'en',
        birthDate: dob,
        gender: 'male',
      );

      expect(guest.birthDate, dob);
      expect(guest.gender, 'male');
    });

    test('Guest entity copyWith updates birthDate and gender correctly', () {
      final dob1 = DateTime(1990, 5, 15);
      final dob2 = DateTime(1995, 8, 20);
      final guest = Guest(
        id: 'test-guest-1',
        name: 'John Doe',
        languageCode: 'en',
        birthDate: dob1,
        gender: 'male',
      );

      final updated = guest.copyWith(
        birthDate: dob2,
        gender: 'female',
      );

      expect(updated.birthDate, dob2);
      expect(updated.gender, 'female');
      expect(updated.name, 'John Doe');
    });

    test('GuestModel maps JSON correctly', () {
      final dob = DateTime(1990, 5, 15);
      final json = {
        'id': 'g123',
        'user_id': 'u456',
        'full_name': 'Jane Doe',
        'birth_date': dob.toUtc().toIso8601String(),
        'gender': 'female',
      };

      final model = GuestModel.fromJson(json);

      expect(model.id, 'g123');
      expect(model.fullName, 'Jane Doe');
      expect(model.birthDate?.toLocal().year, dob.year);
      expect(model.birthDate?.toLocal().month, dob.month);
      expect(model.birthDate?.toLocal().day, dob.day);
      expect(model.gender, 'female');

      final serialized = model.toJson();
      expect(serialized['birth_date'], dob.toUtc().toIso8601String());
      expect(serialized['gender'], 'female');
    });
  });
}
