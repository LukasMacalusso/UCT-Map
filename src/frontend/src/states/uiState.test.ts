import { describe, it, expect, vi, beforeEach } from 'vitest';
import { useUiState } from './uiState';

describe('uiState', () => {
  beforeEach(() => {
    vi.useFakeTimers();
    useUiState.setState({ activePanel: 'none', editorToast: null, globalAlert: null });
  });

  it('opens and closes panel', () => {
    expect(useUiState.getState().activePanel).toBe('none');
    useUiState.getState().openPanel('userProfile');
    expect(useUiState.getState().activePanel).toBe('userProfile');
    useUiState.getState().closePanel();
    expect(useUiState.getState().activePanel).toBe('none');
  });

  it('notifies editor with toast and auto-clears after timeout', () => {
    useUiState.getState().notifyEditor('Saved successfully', 'success');
    expect(useUiState.getState().editorToast?.message).toBe('Saved successfully');
    expect(useUiState.getState().editorToast?.type).toBe('success');

    vi.advanceTimersByTime(4200);
    expect(useUiState.getState().editorToast).toBeNull();
  });

  it('shows and closes global alert with default confirm option and custom options', () => {
    const onConfirm = vi.fn();
    useUiState.getState().showAlert({
      title: 'Alerta',
      description: 'Descripción de prueba',
      onConfirm,
    });

    const alert1 = useUiState.getState().globalAlert;
    expect(alert1?.title).toBe('Alerta');
    expect(alert1?.options).toHaveLength(1);
    expect(alert1?.options[0].label).toBe('Entendido');

    alert1?.options[0].onClick();
    expect(onConfirm).toHaveBeenCalledTimes(1);
    expect(useUiState.getState().globalAlert).toBeNull();

    const customClick = vi.fn();
    useUiState.getState().showAlert({
      title: 'Confirmación',
      description: 'Elige una opción',
      initialDurationMs: 1500,
      options: [{ label: 'Aceptar', color: 'red', onClick: customClick }],
    });

    const alert2 = useUiState.getState().globalAlert;
    expect(alert2?.initialDurationMs).toBe(1500);
    alert2?.options[0].onClick();
    expect(customClick).toHaveBeenCalledTimes(1);
    expect(useUiState.getState().globalAlert).toBeNull();
  });
});
