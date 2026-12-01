import { createContext, useContext } from 'react';

export const ModalOverlayContext = createContext(false);

export const useIsInsideModal = () => useContext(ModalOverlayContext);
