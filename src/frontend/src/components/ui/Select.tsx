import React, { useState, useRef, useEffect, useCallback } from 'react';
import { createPortal } from 'react-dom';
import { useIsInsideModal } from '../layout/modalOverlayContext';

interface SelectProps extends Omit<React.SelectHTMLAttributes<HTMLSelectElement>, 'onChange'> {
  label?: string;
  labelColor?: string;
  options: { value: string; label: string }[];
  error?: string;
  value?: string;
  onChange?: (value: string) => void;
  icon?: React.ReactNode;
}

interface DropdownPosition {
  top?: number;
  bottom?: number;
  left: number;
  width: number;
}

export const Select = React.forwardRef<HTMLSelectElement, SelectProps>(
  ({ label, labelColor = 'text-white', options, error, className = '', value, onChange, icon, ...props }, ref) => {
    const isInsideModal = useIsInsideModal();
    const [isOpen, setIsOpen] = useState(false);
    const [selectedValue, setSelectedValue] = useState(value || '');
    const [dropdownPosition, setDropdownPosition] = useState<DropdownPosition>({
      top: 0,
      left: 0,
      width: 0,
    });
    const containerRef = useRef<HTMLDivElement>(null);
    const triggerRef = useRef<HTMLButtonElement>(null);
    const dropdownRef = useRef<HTMLDivElement>(null);

    useEffect(() => {
      if (value !== undefined) {
        setSelectedValue(value);
      }
    }, [value]);

    const updateDropdownPosition = useCallback(() => {
      if (!triggerRef.current) return;
      const rect = triggerRef.current.getBoundingClientRect();
      const gap = 8;
      const maxMenuHeight = 248;
      const spaceBelow = window.innerHeight - rect.bottom - gap;
      const spaceAbove = rect.top - gap;
      const openUpward = spaceBelow < maxMenuHeight && spaceAbove > spaceBelow;

      setDropdownPosition({
        left: rect.left,
        width: rect.width,
        ...(openUpward
          ? { bottom: window.innerHeight - rect.top + gap }
          : { top: rect.bottom + gap }),
      });
    }, []);

    useEffect(() => {
      if (!isOpen || !isInsideModal) return;
      updateDropdownPosition();

      const handleReposition = () => updateDropdownPosition();
      window.addEventListener('resize', handleReposition);
      window.addEventListener('scroll', handleReposition, true);
      return () => {
        window.removeEventListener('resize', handleReposition);
        window.removeEventListener('scroll', handleReposition, true);
      };
    }, [isOpen, isInsideModal, updateDropdownPosition]);

    useEffect(() => {
      const handleClickOutside = (event: MouseEvent) => {
        const target = event.target as Node;
        if (
          containerRef.current &&
          !containerRef.current.contains(target) &&
          (!dropdownRef.current || !dropdownRef.current.contains(target))
        ) {
          setIsOpen(false);
        }
      };
      document.addEventListener('mousedown', handleClickOutside);
      return () => document.removeEventListener('mousedown', handleClickOutside);
    }, []);

    const handleSelect = (val: string) => {
      setSelectedValue(val);
      setIsOpen(false);
      if (onChange) {
        onChange(val);
      }
    };

    const selectedLabel = options.find(o => o.value === selectedValue)?.label || 'Selecciona una opción';

    return (
      <div className="flex flex-col gap-1 w-full min-w-0 relative" ref={containerRef}>
        {label && (
          <label className={`text-sm font-semibold ${labelColor}`}>
            {label}
          </label>
        )}

        <div className="relative w-full">

          <button
            ref={triggerRef}
            type="button"
            onClick={() => {
              if (!isOpen) updateDropdownPosition();
              setIsOpen(!isOpen);
            }}
            title={selectedLabel}
            className={`flex items-center justify-between gap-2 w-full px-4 py-3 border-2 rounded-xl outline-none bg-white transition-colors duration-200 cursor-pointer z-10 relative overflow-hidden
              ${error ? 'border-red-300' : 'border-gray-400'}
              ${className}
            `}
          >
            <span className={`font-medium flex items-center gap-2 min-w-0 flex-1 overflow-hidden ${selectedValue ? 'text-gray-900' : 'text-gray-500'}`}>
              {icon && <span className="text-page-dark flex items-center flex-shrink-0">{icon}</span>}
              <span className="truncate">{selectedLabel}</span>
            </span>

            <svg
              className={`w-5 h-5 flex-shrink-0 text-gray-400 transition-transform duration-300 ease-[cubic-bezier(0.16,1,0.3,1)] ${isOpen ? 'rotate-180' : ''}`}
              fill="none" stroke="currentColor" viewBox="0 0 24 24"
            >
              <path strokeLinecap="round" strokeLinejoin="round" strokeWidth="2" d="M19 9l-7 7-7-7" />
            </svg>
          </button>


          <div
            className={`absolute inset-0 rounded-xl pointer-events-none p-[4px] transition-[clip-path] duration-300 ease-out z-20
              ${error
                ? 'animate-error-pulse [clip-path:inset(-10px_-10px_-10px_-10px)]'
                : `bg-[linear-gradient(to_right,var(--color-page-blue)_50%,var(--color-page-yellow)_50%)] ${isOpen ? '[clip-path:inset(-10px_-10px_-10px_-10px)]' : '[clip-path:inset(-10px_100%_-10px_0)]'}`
              }
            `}
            style={{
              WebkitMask: 'linear-gradient(#fff 0 0) content-box, linear-gradient(#fff 0 0)',
              WebkitMaskComposite: 'xor',
              maskComposite: 'exclude'
            }}
          />
        </div>


        {isInsideModal ? (
          createPortal(
            <div
              ref={dropdownRef}
              style={
                isOpen
                  ? {
                      top: dropdownPosition.top,
                      bottom: dropdownPosition.bottom,
                      left: dropdownPosition.left,
                      width: dropdownPosition.width,
                    }
                  : { top: -9999, left: -9999, width: 0 }
              }
              className={`fixed z-[200] ${
                isOpen ? 'opacity-100' : 'opacity-0 pointer-events-none'
              }`}
            >
              <div className="bg-white border border-gray-200 rounded-xl shadow-[0_10px_25px_rgba(0,0,0,0.15)] p-2 flex flex-col gap-1 max-h-60 overflow-y-auto">
                {options.map((opt) => (
                  <button
                    key={opt.value}
                    type="button"
                    title={opt.label}
                    tabIndex={isOpen ? 0 : -1}
                    onClick={(e) => {
                      e.stopPropagation();
                      handleSelect(opt.value);
                    }}
                    className={`w-full text-left px-4 py-2.5 rounded-xl transition-all duration-200 ease-out font-medium truncate cursor-pointer
                      ${selectedValue === opt.value ? 'bg-blue-50 text-page-blue' : 'hover:bg-gray-100 text-gray-700 hover:translate-x-2'}
                    `}
                  >
                    {opt.label}
                  </button>
                ))}
              </div>
            </div>,
            document.body,
          )
        ) : (
          <div
            className={`absolute top-[calc(100%+0.5rem)] left-0 right-0 grid transition-all duration-500 ease-[cubic-bezier(0.16,1,0.3,1)] z-50
              ${isOpen ? 'grid-rows-[1fr] opacity-100' : 'grid-rows-[0fr] opacity-0 pointer-events-none'}
            `}
          >
            <div className="overflow-hidden">
              <div className="bg-white border border-gray-200 rounded-xl shadow-[0_10px_25px_rgba(0,0,0,0.1)] p-2 flex flex-col gap-1 max-h-60 overflow-y-auto">
                {options.map((opt, index) => (
                  <div
                    key={opt.value}
                    style={{
                      transitionDelay: isOpen ? `${index * 40}ms` : '0ms',
                    }}
                    className={`transition-all duration-500 ease-out
                      ${isOpen ? 'opacity-100 translate-x-0' : 'opacity-0 -translate-x-4 pointer-events-none'}
                    `}
                  >
                    <button
                      type="button"
                      title={opt.label}
                      onClick={(e) => {
                        e.stopPropagation();
                        handleSelect(opt.value);
                      }}
                      className={`w-full text-left px-4 py-2.5 rounded-xl transition-all duration-200 ease-out font-medium truncate
                        ${selectedValue === opt.value ? 'bg-blue-50 text-page-blue' : 'hover:bg-gray-100 text-gray-700 hover:translate-x-2'}
                      `}
                    >
                      {opt.label}
                    </button>
                  </div>
                ))}
              </div>
            </div>
          </div>
        )}


        <select ref={ref} value={selectedValue} className="hidden" disabled {...props}>
          <option value={selectedValue}>{selectedLabel}</option>
        </select>

        {error && <span className="text-xs text-red-500 pl-4">{error}</span>}
      </div>
    );
  }
);

Select.displayName = 'Select';
