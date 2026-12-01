import { describe, it, expect, afterEach } from 'vitest';
import { render, screen, fireEvent, act } from '@testing-library/react';
import { MemoryRouter } from 'react-router-dom';
import { AppRouter } from '../router/AppRouter';
import { MobileDownloadView } from './MobileDownloadView';
import { isMobileEnvironment } from '../hooks/useIsMobileDevice';
import { renderWithQueryClient } from '../test/renderWithQueryClient';

describe('MobileDownloadView & Mobile OS Detection', () => {
  const originalUserAgent = navigator.userAgent;

  afterEach(() => {
    Object.defineProperty(navigator, 'userAgent', {
      writable: true,
      configurable: true,
      value: originalUserAgent,
    });
  });

  it('detects mobile operating systems strictly by User-Agent and ignores desktop zoom/viewport', () => {
    expect(isMobileEnvironment('Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X)')).toBe(true);
    expect(isMobileEnvironment('Mozilla/5.0 (Linux; Android 14; Pixel 8)')).toBe(true);
    expect(isMobileEnvironment('Mozilla/5.0 (X11; Linux x86_64)')).toBe(false);
    expect(isMobileEnvironment('Mozilla/5.0 (Windows NT 10.0; Win64; x64)')).toBe(false);
  });

  it('renders MobileDownloadView without location caption and shows feedback when the fake download button is clicked', () => {
    render(<MobileDownloadView />);

    expect(
      screen.getByRole('heading', { name: /en la comodidad de tu bolsillo/i }),
    ).toBeInTheDocument();
    expect(screen.queryByText('Campus San Francisco')).not.toBeInTheDocument();

    const downloadButton = screen.getByRole('button', {
      name: /descargar app móvil/i,
    });
    expect(downloadButton).toBeInTheDocument();
    expect(screen.queryByRole('status')).not.toBeInTheDocument();

    fireEvent.click(downloadButton);

    expect(screen.getByRole('status')).toHaveTextContent(
      /estará disponible para descarga directa muy pronto/i,
    );
  });

  it('redirects the whole AppRouter to MobileDownloadView only when on a mobile OS User-Agent', () => {
    Object.defineProperty(navigator, 'userAgent', {
      writable: true,
      configurable: true,
      value: 'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36',
    });

    renderWithQueryClient(
      <MemoryRouter initialEntries={['/login']}>
        <AppRouter />
      </MemoryRouter>,
    );

    expect(
      screen.getByRole('heading', { name: /en la comodidad de tu bolsillo/i }),
    ).toBeInTheDocument();

    act(() => {
      Object.defineProperty(navigator, 'userAgent', {
        writable: true,
        configurable: true,
        value: 'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36',
      });
      window.dispatchEvent(new Event('resize'));
    });

    expect(
      screen.queryByRole('heading', { name: /en la comodidad de tu bolsillo/i }),
    ).not.toBeInTheDocument();
  });
});
