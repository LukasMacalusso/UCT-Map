export interface EditorToast {
  id: number;
  message: string;
  type?: 'success' | 'info' | 'error';
}
