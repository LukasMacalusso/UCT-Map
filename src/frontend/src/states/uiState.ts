import { create } from 'zustand';
import type { ActionOption } from '../interfaces/ui/ActionOption';
import type { EditorToast } from '../interfaces/ui/EditorToast';
import type { GlobalAlertConfig } from '../interfaces/ui/GlobalAlertConfig';
import type { ShowAlertInput } from '../interfaces/ui/ShowAlertInput';

export type { EditorToast };

type Panel = 'none' | 'userProfile';

interface UiState {
  activePanel: Panel;
  inspectedUserId: string | null;
  adminSearchQuery: string;
  setAdminSearchQuery: (query: string) => void;
  openPanel: (panel: Panel) => void;
  openUserProfile: (userId?: string | null) => void;
  closePanel: () => void;
  editorToast: EditorToast | null;
  setEditorToast: (toast: EditorToast | null) => void;
  notifyEditor: (message: string, type?: 'success' | 'info' | 'error') => void;
  globalAlert: GlobalAlertConfig | null;
  showAlert: (config: ShowAlertInput) => void;
  closeAlert: () => void;
}

let toastTimer: ReturnType<typeof setTimeout> | null = null;
let toastCounter = 0;
let alertCounter = 0;

export const useUiState = create<UiState>((set) => ({
  activePanel: 'none',
  inspectedUserId: null,
  adminSearchQuery: '',
  setAdminSearchQuery: (query) => set({ adminSearchQuery: query }),
  openPanel: (panel) => set({ activePanel: panel, inspectedUserId: null }),
  openUserProfile: (userId = null) =>
    set({ activePanel: 'userProfile', inspectedUserId: userId ?? null }),
  closePanel: () => set({ activePanel: 'none', inspectedUserId: null }),
  editorToast: null,
  setEditorToast: (toast) => set({ editorToast: toast }),
  notifyEditor: (message, type = 'success') => {
    if (toastTimer) clearTimeout(toastTimer);
    toastCounter += 1;
    set({ editorToast: { id: toastCounter, message, type } });
    toastTimer = setTimeout(() => {
      set({ editorToast: null });
    }, 4100);
  },
  globalAlert: null,
  showAlert: ({
    title,
    description,
    initialDurationMs = 0,
    confirmLabel = 'Entendido',
    color = 'blue',
    onConfirm,
    options,
  }) => {
    alertCounter += 1;
    const resolvedOptions: ActionOption[] =
      options && options.length > 0
        ? options.map((opt) => ({
            ...opt,
            onClick: () => {
              set({ globalAlert: null });
              opt.onClick();
            },
          }))
        : [
            {
              label: confirmLabel,
              color,
              onClick: () => {
                set({ globalAlert: null });
                onConfirm?.();
              },
            },
          ];

    set({
      globalAlert: {
        id: alertCounter,
        title,
        description,
        initialDurationMs,
        options: resolvedOptions,
      },
    });
  },
  closeAlert: () => set({ globalAlert: null }),
}));
