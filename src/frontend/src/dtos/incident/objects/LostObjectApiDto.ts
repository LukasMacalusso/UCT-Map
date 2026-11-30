import type { PhotoMetadataDto } from "../PhotoMetadataDto";

export interface LostObjectApiDto {
  lostObjectId?: string;
  id?: string;
  userRefId?: string;
  title: string;
  description: string;
  date: string;
  status: string;
  photoUrl?: string | null;
  photos?: PhotoMetadataDto[] | null;
  structureId: string;
}
