import { parseLostObjectStatus } from "../../../constants/lostObjectsStatus";
import type { LostObjectApiDto } from "./LostObjectApiDto";
import type { LostObjectDto } from "./LostObjectDto";

export const mapLostObject = (dto: LostObjectApiDto): LostObjectDto => {
  const photoUrlsFromPhotos = (dto.photos ?? [])
    .map((photo) => photo.url)
    .filter((url): url is string => Boolean(url));
  const photoUrls =
    photoUrlsFromPhotos.length > 0
      ? photoUrlsFromPhotos
      : dto.photoUrl
      ? [dto.photoUrl]
      : [];

  return {
    id: dto.lostObjectId ?? dto.id,
    lostObjectId: dto.lostObjectId ?? dto.id,
    userRefId: dto.userRefId,
    title: dto.title,
    description: dto.description,
    reportedAt: dto.date,
    status: parseLostObjectStatus(dto.status),
    photoUrl: photoUrls[0] ?? dto.photoUrl ?? undefined,
    photoUrls,
    photos: dto.photos ?? null,
    structureId: dto.structureId,
  };
};
