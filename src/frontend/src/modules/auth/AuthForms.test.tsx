import { describe, it, expect, vi, beforeEach } from 'vitest';
import { screen, fireEvent } from '@testing-library/react';
import { MemoryRouter } from 'react-router-dom';
import { LoginForm } from './LoginForm';
import { RegisterForm } from './RegisterForm';
import { renderWithQueryClient } from '../../test/renderWithQueryClient';
import { useAuthState } from '../../states/authState';
import { useUiState } from '../../states/uiState';

const { mutateAsyncLoginMock, mutateAsyncRegisterMock } = vi.hoisted(() => ({
  mutateAsyncLoginMock: vi.fn(),
  mutateAsyncRegisterMock: vi.fn(),
}));

vi.mock('../../hooks/useLogin', () => ({
  useLogin: () => ({
    mutateAsync: mutateAsyncLoginMock,
    isPending: false,
    error: null,
    reset: vi.fn(),
  }),
}));

vi.mock('../../hooks/useRegister', () => ({
  useRegister: () => ({
    mutateAsync: mutateAsyncRegisterMock,
    isPending: false,
    error: null,
    reset: vi.fn(),
  }),
}));

describe('AuthForms', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    useAuthState.setState({ token: null, user: null, isAuthenticated: false });
    useUiState.setState({ activePanel: 'none', editorToast: null, globalAlert: null });
  });

  describe('LoginForm', () => {
    it('renders form and submits credentials successfully using user real name', async () => {
      const onSwitchToRegister = vi.fn();
      mutateAsyncLoginMock.mockResolvedValueOnce({
        token:
          'header.' +
          btoa(
            JSON.stringify({
              sub: 'u1',
              email: 'test@uct.cl',
              name: 'Juan Pérez',
              role: 'Student',
            }),
          ) +
          '.sig',
        userId: 'u1',
        email: 'test@uct.cl',
        name: 'Juan Pérez',
      });

      renderWithQueryClient(
        <MemoryRouter>
          <LoginForm onSwitchToRegister={onSwitchToRegister} />
        </MemoryRouter>,
      );

      expect(screen.getByRole('heading', { name: /iniciar sesión/i })).toBeInTheDocument();

      const emailInput = screen.getByPlaceholderText('usuario@uct.cl');
      const passwordInput = screen.getByPlaceholderText('••••••••');

      fireEvent.change(emailInput, { target: { value: 'test@uct.cl' } });
      fireEvent.change(passwordInput, { target: { value: 'password123' } });

      const submitButton = screen.getByRole('button', { name: 'Iniciar Sesión' });
      fireEvent.click(submitButton);

      expect(mutateAsyncLoginMock).toHaveBeenCalledWith({
        email: 'test@uct.cl',
        password: 'password123',
      });

      await vi.waitFor(() => {
        expect(useAuthState.getState().user?.name).toBe('Juan Pérez');
      });

      const registerLink = screen.getByRole('button', { name: 'Regístrate' });
      fireEvent.click(registerLink);
      expect(onSwitchToRegister).toHaveBeenCalled();
    });
  });

  describe('RegisterForm', () => {
    it('renders form and submits registration successfully for @uct.cl and @alu.uct.cl', async () => {
      const onSwitchToLogin = vi.fn();
      mutateAsyncRegisterMock.mockResolvedValueOnce({ id: 'u1' });

      renderWithQueryClient(
        <MemoryRouter>
          <RegisterForm onSwitchToLogin={onSwitchToLogin} />
        </MemoryRouter>,
      );

      expect(screen.getByRole('heading', { name: /crear cuenta/i })).toBeInTheDocument();

      const nameInput = screen.getByPlaceholderText('Ej. Juan Pérez');
      const emailInput = screen.getByPlaceholderText('usuario@uct.cl');
      const passwordInputs = screen.getAllByPlaceholderText('••••••••');

      fireEvent.change(nameInput, { target: { value: 'Juan' } });
      fireEvent.change(emailInput, { target: { value: 'juan@alu.uct.cl' } });
      expect(screen.getByText('Correo institucional UCT válido')).toBeInTheDocument();

      fireEvent.change(passwordInputs[0], { target: { value: 'Password123!' } });
      fireEvent.change(passwordInputs[1], { target: { value: 'Password123!' } });

      const submitButton = screen.getByRole('button', { name: 'Registrarse' });
      fireEvent.click(submitButton);

      expect(mutateAsyncRegisterMock).toHaveBeenCalledWith({
        name: 'Juan',
        email: 'juan@alu.uct.cl',
        password: 'Password123!',
      });

      const loginLink = screen.getByText('Inicia sesión');
      fireEvent.click(loginLink);
      expect(onSwitchToLogin).toHaveBeenCalled();
    });

    it('shows visual feedback error and blocks registration for non-institutional email', () => {
      renderWithQueryClient(
        <MemoryRouter>
          <RegisterForm onSwitchToLogin={vi.fn()} />
        </MemoryRouter>,
      );

      const nameInput = screen.getByPlaceholderText('Ej. Juan Pérez');
      const emailInput = screen.getByPlaceholderText('usuario@uct.cl');
      const passwordInputs = screen.getAllByPlaceholderText('••••••••');

      fireEvent.change(nameInput, { target: { value: 'Juan' } });
      fireEvent.change(emailInput, { target: { value: 'juan@gmail.com' } });
      fireEvent.blur(emailInput);

      expect(
        screen.getByText('Solo se permiten correos institucionales (@uct.cl o @alu.uct.cl)'),
      ).toBeInTheDocument();

      fireEvent.change(passwordInputs[0], { target: { value: 'Password123!' } });
      fireEvent.change(passwordInputs[1], { target: { value: 'Password123!' } });

      const submitButton = screen.getByRole('button', { name: 'Registrarse' });
      fireEvent.click(submitButton);

      expect(useUiState.getState().globalAlert?.description).toBe(
        'Debes utilizar un correo institucional terminado en @uct.cl o @alu.uct.cl.',
      );
      expect(mutateAsyncRegisterMock).not.toHaveBeenCalled();
    });

    it('shows global alert when passwords do not match', () => {
      renderWithQueryClient(
        <MemoryRouter>
          <RegisterForm onSwitchToLogin={vi.fn()} />
        </MemoryRouter>,
      );

      const passwordInputs = screen.getAllByPlaceholderText('••••••••');
      fireEvent.change(passwordInputs[0], { target: { value: 'pass1' } });
      fireEvent.change(passwordInputs[1], { target: { value: 'pass2' } });

      const submitButton = screen.getByRole('button', { name: 'Registrarse' });
      fireEvent.click(submitButton);

      expect(useUiState.getState().globalAlert?.title).toBe('Contraseñas no coinciden');
      expect(mutateAsyncRegisterMock).not.toHaveBeenCalled();
    });

    it('shows global alert when password does not meet security rules', () => {
      renderWithQueryClient(
        <MemoryRouter>
          <RegisterForm onSwitchToLogin={vi.fn()} />
        </MemoryRouter>,
      );

      const emailInput = screen.getByPlaceholderText('usuario@uct.cl');
      const passwordInputs = screen.getAllByPlaceholderText('••••••••');
      fireEvent.change(emailInput, { target: { value: 'juan@uct.cl' } });
      fireEvent.change(passwordInputs[0], { target: { value: 'short' } });
      fireEvent.change(passwordInputs[1], { target: { value: 'short' } });

      const submitButton = screen.getByRole('button', { name: 'Registrarse' });
      fireEvent.click(submitButton);

      expect(useUiState.getState().globalAlert?.title).toBe('Contraseña insegura');
      expect(mutateAsyncRegisterMock).not.toHaveBeenCalled();
    });
  });
});
