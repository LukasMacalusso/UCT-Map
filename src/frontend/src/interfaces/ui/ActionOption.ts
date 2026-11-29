import type { PageColor } from '../../constants/colors';

export interface ActionOption {
  label: string;
  color?: PageColor;
  onClick: () => void;
}
