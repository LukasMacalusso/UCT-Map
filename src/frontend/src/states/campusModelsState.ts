import { create } from 'zustand';
import type { CampusModel3D } from '../interfaces/CampusModel3D';
import { DEFAULT_CAMPUS_MODELS } from '../utils/campusModelsRegistry';

interface CampusModelsState {
  models: CampusModel3D[];
  addModel: (model: CampusModel3D) => void;
  updateModel: (id: string, patch: Partial<CampusModel3D>) => void;
  removeModel: (id: string) => void;
  setModels: (models: CampusModel3D[]) => void;
  resetToSaved: () => void;
}

const cloneDefaults = (): CampusModel3D[] =>
  DEFAULT_CAMPUS_MODELS.map((m) => ({
    ...m,
    coordinates: [...m.coordinates] as [number, number],
    rotation: [...m.rotation] as [number, number, number],
    scale: [...m.scale] as [number, number, number],
  }));

export const useCampusModelsState = create<CampusModelsState>((set) => ({
  models: cloneDefaults(),

  addModel: (model) =>
    set((state) => ({
      models: [...state.models, model],
    })),

  updateModel: (id, patch) =>
    set((state) => ({
      models: state.models.map((item) =>
        item.id === id ? { ...item, ...patch } : item,
      ),
    })),

  removeModel: (id) =>
    set((state) => ({
      models: state.models.filter((item) => item.id !== id),
    })),

  setModels: (models) => set({ models }),

  resetToSaved: () => set({ models: cloneDefaults() }),
}));
