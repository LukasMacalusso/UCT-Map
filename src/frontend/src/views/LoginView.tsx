import { useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { useAuthState } from '../states/authState';
import { Button } from '../components/ui/Button';
import { GlobalModals } from '../components/layout/GlobalModals';
import { CampusBackgroundCarousel } from '../components/media/CampusBackgroundCarousel';
import { LoginForm } from '../modules/auth/LoginForm';
import { RegisterForm } from '../modules/auth/RegisterForm';
import logoUrl from '../assets/svg/logo.svg';

export const LoginView = () => {
  const navigate = useNavigate();
  const logout = useAuthState((state) => state.logout);
  const [isRegistering, setIsRegistering] = useState(false);

  const handleGuest = () => {
    logout();
    navigate('/map');
  };

  return (
    <div className="w-full h-screen min-h-[500px] flex items-center justify-center lg:justify-start lg:pl-12 p-4 font-sans relative overflow-hidden bg-page-dark">
      <CampusBackgroundCarousel showLocationInfo={true} />

      {/* Left panel */}
      <div className="w-full max-w-md lg:max-w-[30.75rem] max-h-[94vh] my-auto bg-gradient-to-b from-page-blue from-50% to-page-yellow to-50% p-1 rounded-[1.875rem] shadow-2xl relative z-10 flex flex-col">
        <div className="w-full flex-1 bg-white rounded-[1.625rem] p-6 sm:p-8 flex flex-col overflow-y-auto overflow-x-hidden">
          <div className="flex-grow flex flex-col justify-center">
            {/* Header */}
            <div className="flex items-center mb-5 sm:mb-6 flex-shrink-0">
              <img src={logoUrl} alt="UCT Logo" className="w-14 h-14 sm:w-16 sm:h-16 object-contain" />
              <div className="ml-4 flex flex-col justify-center font-logo">
                <span className="text-gray-800 font-black text-2xl sm:text-3xl leading-none tracking-wide block">UCT</span>
                <span className="text-gray-800 font-black text-2xl sm:text-3xl leading-none tracking-wide block">MAP</span>
              </div>
            </div>

            {/* Dynamic Form Area with Animations */}
            <div className="grid overflow-visible w-full">
              {/* Login View */}
              <div
                className={`col-start-1 row-start-1 w-full transition-all duration-500 ease-in-out ${
                  isRegistering ? '-translate-x-8 opacity-0 pointer-events-none' : 'translate-x-0 opacity-100'
                }`}
              >
                <LoginForm onSwitchToRegister={() => setIsRegistering(true)} />
              </div>

              {/* Register View */}
              <div
                className={`col-start-1 row-start-1 w-full transition-all duration-500 ease-in-out ${
                  isRegistering ? 'translate-x-0 opacity-100' : 'translate-x-8 opacity-0 pointer-events-none'
                }`}
              >
                <RegisterForm onSwitchToLogin={() => setIsRegistering(false)} />
              </div>
            </div>
          </div>

          <div className="mt-3 pt-3 flex-shrink-0">
            <div className="flex items-center mb-3">
              <div className="flex-grow border-t border-gray-200"></div>
              <span className="px-3 text-xs text-gray-400 font-medium">O bien</span>
              <div className="flex-grow border-t border-gray-200"></div>
            </div>

            <Button
              type="button"
              variant="outline"
              color="gray"
              size="md"
              className="w-full font-semibold"
              onClick={handleGuest}
            >
              Continuar como invitado
            </Button>
          </div>
        </div>
      </div>

      <GlobalModals />
    </div>
  );
};
