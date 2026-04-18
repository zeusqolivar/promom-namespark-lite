import { Injectable, NotFoundException } from '@nestjs/common';
import { nameSeed } from './data/name-seed';
import { SearchNameSparkDto } from './dto/search-name-spark.dto';
import { UpdateNameFavoriteDto } from './dto/update-name-favorite.dto';
import { NameGender } from '../shared/enums/name-gender.enum';
import { NameDetail, NameSearchResult } from './name-spark.types';

function cloneSeedNames(): NameDetail[] {
  return nameSeed.map((item) => ({
    ...item,
    styles: [...item.styles],
  }));
}

const SCORE_STARTING_LETTER_MATCH = 50;
const SCORE_ORIGIN_MATCH = 30;
const SCORE_GENDER_EXACT_MATCH = 20;
const SCORE_GENDER_UNISEX_PARTIAL = 10;
const DEFAULT_RESULT_LIMIT = 10;

@Injectable()
export class NameSparkService {
  private readonly names = cloneSeedNames();

  search(input: SearchNameSparkDto): NameSearchResult[] {
    const startingLetter = input.startingLetter?.toUpperCase();
    const origins = input.origins ?? [];
    const gender = input.gender;
    const limit = input.limit ?? DEFAULT_RESULT_LIMIT;

    const matches = this.names.filter((name) => {
      if (startingLetter && name.name[0].toUpperCase() !== startingLetter) {
        return false;
      }
      if (origins.length > 0 && !origins.includes(name.origin)) {
        return false;
      }
      if (gender && !this.genderMatches(gender, name.gender)) {
        return false;
      }
      return true;
    });

    const scored = matches
      .map((name) => ({
        name,
        score: this.scoreName(name, { startingLetter, origins, gender }),
      }))
      .sort((a, b) => {
        if (a.score !== b.score) return b.score - a.score;
        if (a.name.name !== b.name.name) {
          return a.name.name.localeCompare(b.name.name);
        }
        return a.name.id.localeCompare(b.name.id);
      });

    return scored
      .slice(0, limit)
      .map(({ name, score }) => this.toSearchResult(name, score));
  }

  getNameDetail(id: string): NameDetail {
    const name = this.findNameOrThrow(id);
    return this.toDetail(name);
  }

  updateFavorite(id: string, input: UpdateNameFavoriteDto): NameDetail {
    const name = this.findNameOrThrow(id);
    name.isFavorite = input.isFavorite;
    return this.toDetail(name);
  }

  private genderMatches(
    requested: NameGender,
    actual: NameGender,
  ): boolean {
    if (requested === actual) return true;
    if (requested === NameGender.Unisex) return false;
    return actual === NameGender.Unisex;
  }

  private scoreName(
    name: NameDetail,
    filters: {
      startingLetter?: string;
      origins: ReadonlyArray<NameDetail['origin']>;
      gender?: NameGender;
    },
  ): number {
    let score = 0;

    if (
      filters.startingLetter &&
      name.name[0].toUpperCase() === filters.startingLetter
    ) {
      score += SCORE_STARTING_LETTER_MATCH;
    }

    if (filters.origins.length > 0 && filters.origins.includes(name.origin)) {
      score += SCORE_ORIGIN_MATCH;
    }

    if (filters.gender) {
      if (filters.gender === name.gender) {
        score += SCORE_GENDER_EXACT_MATCH;
      } else if (
        name.gender === NameGender.Unisex &&
        filters.gender !== NameGender.Unisex
      ) {
        score += SCORE_GENDER_UNISEX_PARTIAL;
      }
    }

    return score;
  }

  private findNameOrThrow(id: string): NameDetail {
    const name = this.names.find((entry) => entry.id === id);

    if (!name) {
      throw new NotFoundException(`Name ${id} was not found.`);
    }

    return name;
  }

  private toSearchResult(
    name: NameDetail,
    matchScore: number,
  ): NameSearchResult {
    return {
      id: name.id,
      name: name.name,
      meaning: name.meaning,
      gender: name.gender,
      origin: name.origin,
      matchScore,
      isFavorite: name.isFavorite,
    };
  }

  private toDetail(name: NameDetail): NameDetail {
    return {
      ...name,
      styles: [...name.styles],
    };
  }
}
