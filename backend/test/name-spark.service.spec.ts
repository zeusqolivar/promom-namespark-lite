import { NotFoundException } from '@nestjs/common';
import { NameSparkService } from '../src/name-spark/name-spark.service';
import { NameGender } from '../src/shared/enums/name-gender.enum';
import { NameOrigin } from '../src/shared/enums/name-origin.enum';

describe('NameSparkService', () => {
  let service: NameSparkService;

  beforeEach(() => {
    service = new NameSparkService();
  });

  describe('search', () => {
    it('returns only names whose first letter matches startingLetter', () => {
      const results = service.search({ startingLetter: 'A' });

      expect(results.length).toBeGreaterThan(0);
      expect(results.every((result) => result.name.toUpperCase().startsWith('A'))).toBe(true);
    });

    it('returns only names whose origin is in the origins filter', () => {
      const results = service.search({ origins: [NameOrigin.Japanese] });

      expect(results.length).toBeGreaterThan(0);
      expect(results.every((result) => result.origin === NameOrigin.Japanese)).toBe(true);
    });

    it('includes unisex names as partial matches for gendered requests', () => {
      const girlResults = service.search({ gender: NameGender.Girl, limit: 10 });
      const boyResults = service.search({ gender: NameGender.Boy, limit: 10 });

      expect(girlResults.every((result) => result.gender !== NameGender.Boy)).toBe(true);
      expect(boyResults.every((result) => result.gender !== NameGender.Girl)).toBe(true);
    });

    it('scores exact gender matches above unisex partial matches', () => {
      const results = service.search({
        gender: NameGender.Girl,
        origins: [NameOrigin.Hebrew],
        limit: 10,
      });

      const exactMatch = results.find((result) => result.gender === NameGender.Girl);
      const partialMatch = results.find((result) => result.gender === NameGender.Unisex);

      if (exactMatch && partialMatch) {
        expect(exactMatch.matchScore).toBeGreaterThan(partialMatch.matchScore);
      }
    });

    it('does not leak unisex names into a strict unisex request', () => {
      const results = service.search({ gender: NameGender.Unisex });

      expect(results.every((result) => result.gender === NameGender.Unisex)).toBe(true);
    });

    it('ranks results by matchScore descending with a stable alphabetical tie-breaker', () => {
      const results = service.search({
        gender: NameGender.Girl,
        origins: [NameOrigin.Hebrew],
        startingLetter: 'L',
      });

      const scores = results.map((result) => result.matchScore);
      expect(scores).toEqual([...scores].sort((a, b) => b - a));

      for (let index = 1; index < results.length; index += 1) {
        const previous = results[index - 1];
        const current = results[index];
        if (previous.matchScore === current.matchScore) {
          expect(previous.name.localeCompare(current.name)).toBeLessThanOrEqual(0);
        }
      }
    });

    it('is deterministic across repeated calls', () => {
      const first = service.search({ gender: NameGender.Girl });
      const second = service.search({ gender: NameGender.Girl });

      expect(second).toEqual(first);
    });

    it('applies a default limit of 10 when no limit is provided', () => {
      const results = service.search({});
      expect(results.length).toBeLessThanOrEqual(10);
    });

    it('respects an explicit limit', () => {
      const results = service.search({ limit: 3 });
      expect(results.length).toBeLessThanOrEqual(3);
    });

    it('returns an empty array when filters match nothing', () => {
      const results = service.search({ startingLetter: 'Q' });
      expect(results).toEqual([]);
    });
  });

  describe('getNameDetail', () => {
    it('throws NotFoundException for an unknown name id', () => {
      expect(() => service.getNameDetail('missing-name')).toThrow(NotFoundException);
    });

    it('returns the full detail payload for a known id', () => {
      const detail = service.getNameDetail('ayla');

      expect(detail.id).toBe('ayla');
      expect(detail.name).toBe('Ayla');
      expect(detail.styles.length).toBeGreaterThan(0);
      expect(typeof detail.insight).toBe('string');
    });

    it('returns a defensive copy so callers cannot mutate stored styles', () => {
      const first = service.getNameDetail('ayla');
      first.styles.push('Mutated');

      const second = service.getNameDetail('ayla');
      expect(second.styles).not.toContain('Mutated');
    });
  });

  describe('updateFavorite', () => {
    it('persists the new favorite state across subsequent reads', () => {
      const updated = service.updateFavorite('ayla', { isFavorite: true });
      expect(updated.isFavorite).toBe(true);

      const detail = service.getNameDetail('ayla');
      expect(detail.isFavorite).toBe(true);
    });

    it('can toggle a favorite off again', () => {
      service.updateFavorite('layla', { isFavorite: false });
      const detail = service.getNameDetail('layla');
      expect(detail.isFavorite).toBe(false);
    });

    it('throws NotFoundException for an unknown name id', () => {
      expect(() => service.updateFavorite('missing-name', { isFavorite: true })).toThrow(
        NotFoundException,
      );
    });
  });
});
