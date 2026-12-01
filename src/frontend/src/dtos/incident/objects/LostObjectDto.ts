import type { LostObjectStatus } from "../../../constants/lostObjectsStatus";
import type { PhotoMetadataDto } from "../PhotoMetadataDto";

export interface LostObjectDto {
  id?: string;
  lostObjectId?: string;
  userRefId?: string;
  title: string;
  description: string;
  reportedAt: string;
  status: LostObjectStatus;
  photoUrl?: string;
  photoUrls?: string[];
  photos?: PhotoMetadataDto[] | null;
  structureId: string;
}
