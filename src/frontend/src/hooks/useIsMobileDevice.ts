import { useState, useEffect } from 'react';

const MOBILE_USER_AGENT_REGEX =
  /Android|webOS|iPhone|iPad|iPod|BlackBerry|IEMobile|Opera Mini/i;
const MOBILE_MAX_WIDTH = 768;

export const isMobileEnvironment = (
  userAgent: string = typeof navigator !== 'undefined' ? navigator.userAgent : '',
  viewportWidth: number = typeof window !== 'undefined' ? window.innerWidth : 1024,
): boolean => {
  if (MOBILE_USER_AGENT_REGEX.test(userAgent)) {
    return true;
  }
  return viewportWidth > 0 && viewportWidth < MOBILE_MAX_WIDTH;
};

export const useIsMobileDevice = (): boolean => {
  const [isMobile, setIsMobile] = useState<boolean>(() => isMobileEnvironment());

  useEffect(() => {
    const handleResize = () => {
      setIsMobile(isMobileEnvironment());
    };

    window.addEventListener('resize', handleResize);
    return () => window.removeEventListener('resize', handleResize);
  }, []);

  return isMobile;
};
