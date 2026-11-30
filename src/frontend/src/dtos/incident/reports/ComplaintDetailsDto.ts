import type { ComplaintStatus } from "../../../constants/complaintStatus";
import type { PhotoMetadataDto } from "../PhotoMetadataDto";

export interface ComplaintDetailsDto {
  title: string;
  description: string;
  status: ComplaintStatus;
  photos?: PhotoMetadataDto[] | null;
}
