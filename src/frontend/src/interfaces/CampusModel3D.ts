export interface CampusModel3D {
  id: string;
  name: string;
  file: string;
  coordinates: [number, number];
  altitude: number;
  rotation: [number, number, number];
  scale: [number, number, number];
  visible?: boolean;
}
