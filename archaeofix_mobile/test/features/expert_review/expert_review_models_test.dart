import 'package:archaeofix_mobile/features/expert_review/data/models/expert_review_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ExpertQueueQuery', () {
    test('normalizes matched status aliases for backend filtering', () {
      expect(
        const ExpertQueueQuery(status: 'Matched').toQueryParameters()['status'],
        'matched',
      );
      expect(
        const ExpertQueueQuery(status: 'MATCHED').toQueryParameters()['status'],
        'matched',
      );
      expect(
        const ExpertQueueQuery(
          status: 'approved',
        ).toQueryParameters()['status'],
        'matched',
      );
      expect(
        const ExpertQueueQuery(
          status: 'accepted',
        ).toQueryParameters()['status'],
        'matched',
      );
      expect(
        const ExpertQueueQuery(
          status: 'rejected',
        ).toQueryParameters()['status'],
        'rejected',
      );
    });

    test('normalizes active review status aliases', () {
      expect(
        const ExpertQueueQuery(
          status: 'UNDER_REVIEW',
        ).toQueryParameters()['status'],
        'in_review',
      );
      expect(
        const ExpertQueueQuery(
          status: 'Needs More Review',
        ).toQueryParameters()['status'],
        'needs_attention',
      );
    });

    test('omits an empty status filter', () {
      expect(
        const ExpertQueueQuery().toQueryParameters(),
        isNot(contains('status')),
      );
    });
  });
}
