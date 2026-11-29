import type { PageColor } from '../../constants/colors';
import type { ActionOption } from './ActionOption';

export interface ShowAlertInput {
  title: string;
  description: string;
  initialDurationMs?: number;
  confirmLabel?: string;
  color?: PageColor;
  onConfirm?: () => void;
  options?: ActionOption[];
}
