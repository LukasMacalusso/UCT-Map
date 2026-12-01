import type { ActionOption } from './ActionOption';

export interface GlobalAlertConfig {
  id: number;
  title: string;
  description: string;
  initialDurationMs: number;
  options: ActionOption[];
}
