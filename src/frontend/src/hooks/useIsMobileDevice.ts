import { useState, useEffect } from 'react';

const MOBILE_OS_USER_AGENT_REGEX =
  /Android|webOS|iPhone|iPad|iPod|BlackBerry|IEMobile|Opera Mini/i;

export const isMobileEnvironment = (
  userAgent: string = typeof navigator !== 'undefined' ? navigator.userAgent : '',
): boolean => {
  return MOBILE_OS_USER_AGENT_REGEX.test(userAgent);
};

export const useIsMobileDevice = (): boolean => {
  const [isMobile, setIsMobile] = useState<boolean>(() => isMobileEnvironment());

  useEffect(() => {
    const handleCheck = () => {
      setIsMobile(isMobileEnvironment());
    };

    window.addEventListener('resize', handleCheck);
    return () => window.removeEventListener('resize', handleCheck);
  }, []);

  return isMobile;
};
