! Runs a memory image on the simulated system:
!     run IMAGE OUTPUT CYCLES [INPUT]
! The image goes to 80200000 (hexadecimal). OUTPUT gets what the program sends, INPUT
! is what it receives.
program run
    use, intrinsic :: iso_fortran_env, only: int8, int64, real64, error_unit
    use fortcpu_sim
    implicit none

    type(fortcpu_state) :: s
    integer(int8), allocatable :: input(:)
    integer(int64) :: cycles, start, finish, rate
    integer :: next, output
    real(real64) :: seconds

    call fortcpu_start(s)
    call load(argument(1), s%ram, int(z'200000'))
    allocate (input(0))
    if (command_argument_count() > 3) input = bytes_of(argument(4))
    open (newunit=output, file=argument(2), access='stream', form='unformatted', &
        status='replace', action='write')
    block
        character(len=:), allocatable :: digits
        digits = argument(3)
        read (digits, *) cycles
    end block

    next = 1
    call system_clock(start, rate)
    do while (s%cycles < cycles .and. s%halted == 0)
        s%received = merge(1, 0, next <= size(input))
        if (next <= size(input)) s%received_byte = iand(int(input(next), int64), 255_int64)
        call fortcpu_run(s, cycles - s%cycles)
        if (s%takes /= 0) next = next + 1
        if (s%sends /= 0) then
            write (output) achar(s%sent_byte)
            flush (output)
        end if
    end do
    call system_clock(finish)
    seconds = real(finish - start, real64)/rate
    write (error_unit, '(i0,a,f0.2,a,f0.2,a)') s%cycles, ' cycles in ', seconds, ' s, ', &
        s%cycles/seconds/1e6_real64, ' MHz'
    if (s%instructions_done > 0) write (error_unit, '(4(i0,a))') s%instructions_done, &
        ' instructions, ', s%jumps_taken, ' jumps taken, ', s%load_waits, &
        ' waits for a loaded value, ', s%crossings, ' accesses across 8 bytes'
    if (s%halted == 0) error stop 'run: not halted'

contains

    subroutine load(file, ram, offset)
        character(len=*), intent(in) :: file
        integer(int64), intent(inout) :: ram(0:)
        integer, intent(in) :: offset
        integer(int8), allocatable :: image(:)

        image = [bytes_of(file), spread(0_int8, 1, 7)]
        associate (words => transfer(image, ram, size(image)/8))
            if (offset/8 + size(words) > size(ram)) error stop 'run: image too large'
            ram(offset/8:offset/8 + size(words) - 1) = words
        end associate
    end subroutine load

    function bytes_of(file) result(bytes)
        character(len=*), intent(in) :: file
        integer(int8), allocatable :: bytes(:)
        integer :: u, length

        open (newunit=u, file=file, access='stream', form='unformatted', &
            status='old', action='read')
        inquire (u, size=length)
        allocate (bytes(length))
        read (u) bytes
        close (u)
    end function bytes_of

    function argument(i) result(value)
        integer, intent(in) :: i
        character(len=:), allocatable :: value
        integer :: length

        call get_command_argument(i, length=length)
        allocate (character(len=length) :: value)
        call get_command_argument(i, value)
    end function argument
end program run
