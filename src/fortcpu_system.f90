! The core with memory at 80000000 (hexadecimal) and a serial interface at 10000000:
! byte 0 receives and sends, byte 5 has the state (1 received, 60 ready to send).
module fortcpu_system
    use forthdl
    use fortcpu_core, only: core
    implicit none
    private
    public :: system

    type, extends(component) :: system
        type(core) :: cpu
        integer :: words = 2**11       ! of 8 bytes
        logical :: counts = .false.    ! count events, for measurements
    contains
        procedure :: build
    end type system

contains

    subroutine build(self)
        class(system), intent(inout) :: self
        type(memory) :: ram
        type(wire) :: instructions, loaded
        type(register) :: from_console, console_word
        type(signal) :: received, received_byte, read, is_console, is_byte_0
        type(signal) :: sends, takes
        integer :: high

        received = input('received', 1)
        received_byte = input('received_byte', 8)
        instructions = wire('instructions', 64)
        loaded = wire('loaded', 64)
        self%cpu%instructions = instructions
        self%cpu%loaded = loaded
        call place(self%cpu, 'cpu')
        associate (cpu => self%cpu)
            high = trailz(self%words) + 2
            ram = memory('ram', self%words, 64)
            instructions%value = ram%read_sync('fetched', cpu%next_pc%bits(high, 3))
            is_console = named('is_console', .not. cpu%address%bit(31))
            call ram%write(cpu%address%bits(high, 3), cpu%data, &
                cpu%store .and. .not. is_console, bytes=cpu%bytes)

            from_console = register('from_console', 1)
            from_console%next = is_console
            console_word = register('console_word', 64)
            console_word%next = constant(0, 17)//constant(3, 2)//constant(0, 4)// &
                received//constant(0, 32)//received_byte
            read = ram%read_sync('read', cpu%address%bits(high, 3))
            loaded%value = merge(console_word, read, from_console)

            is_byte_0 = is_console .and. cpu%address%bits(2, 0) == 0
            sends = cpu%store .and. is_byte_0
            takes = cpu%load .and. is_byte_0
            call output('sends', sends)
            call output('sent_byte', cpu%data%bits(7, 0))
            call output('takes', takes)
            call output('halted', cpu%halted)
            call output('attention', sends .or. takes .or. cpu%halted)
            call count_event(self%counts, 'instructions_done', cpu%done)
            call count_event(self%counts, 'jumps_taken', cpu%taken)
            call count_event(self%counts, 'load_waits', cpu%load_wait)
            call count_event(self%counts, 'crossings', cpu%crossing)
        end associate
    end subroutine build

    ! An output with the number of cycles in which the event was 1, or 0 without counts.
    subroutine count_event(counts, name, event)
        logical, intent(in) :: counts
        character(len=*), intent(in) :: name
        type(signal), intent(in) :: event
        type(register) :: total

        if (.not. counts) then
            call output(name, constant(0, 64))
            return
        end if
        total = register('total_'//name, 64)
        total%next = total + extend(event, 64)
        call output(name, total)
    end subroutine count_event
end module fortcpu_system
