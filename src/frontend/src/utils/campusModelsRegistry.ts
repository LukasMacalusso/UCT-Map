import campusModelsData from '../data/campusModels.json';
import type { CampusModel3D } from '../interfaces/CampusModel3D';

const rawModelModules = import.meta.glob<string>('../assets/models/*.{glb,gltf}', {
  eager: true,
  query: '?url',
  import: 'default',
});

const modelUrlMap: Record<string, string> = {};

Object.entries(rawModelModules).forEach(([path, url]) => {
  const filename = path.split('/').pop();
  if (filename && typeof url === 'string') {
    modelUrlMap[filename] = url;
  }
});

export const AVAILABLE_MODEL_FILES: string[] = Object.keys(modelUrlMap).sort();

export const resolveModelUrl = (filename: string): string | null => {
  const relativeOrAbsolute = modelUrlMap[filename];
  if (!relativeOrAbsolute) return null;

  if (typeof window !== 'undefined' && window.location?.origin) {
    try {
      return new URL(relativeOrAbsolute, window.location.origin).href;
    } catch {
      return relativeOrAbsolute;
    }
  }

  return relativeOrAbsolute;
};

export const DEFAULT_CAMPUS_MODELS: CampusModel3D[] = Array.isArray(campusModelsData)
  ? (campusModelsData as CampusModel3D[])
  : [];

export const formatCampusModelsJson = (models: CampusModel3D[]): string => {
  const clean = models.map((m) => ({
    id: m.id,
    name: m.name,
    file: m.file,
    coordinates: [
      Number(m.coordinates[0].toFixed(7)),
      Number(m.coordinates[1].toFixed(7)),
    ],
    altitude: Number(m.altitude.toFixed(2)),
    rotation: [
      Number(m.rotation[0].toFixed(2)),
      Number(m.rotation[1].toFixed(2)),
      Number(m.rotation[2].toFixed(2)),
    ],
    scale: [
      Number(m.scale[0].toFixed(4)),
      Number(m.scale[1].toFixed(4)),
      Number(m.scale[2].toFixed(4)),
    ],
    ...(m.visible === false ? { visible: false } : {}),
  }));
  return JSON.stringify(clean, null, 2);
};
