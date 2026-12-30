! Tests the instructions on the simulator, translated from the present sources:
! 1. The official tests rv64ui and rv64um.
! 2. Random programs, whose final registers and memory must be those of qemu-riscv64.
! Needs RISC-V GCC and binutils, and qemu-riscv64.
program instructions
    use forthdl
    use fortcpu_system, only: system
    use random_programs, only: write_random_program
    implicit none

    character(len=*), parameter :: official = 'https://github.com/riscv-software-src/riscv-tests'
    character(len=*), parameter :: official_commit = '7cd98fb4c6c96ef2b9c98f232a3538d444eb089e'
    character(len=*), parameter :: folder = 'build/instructions'
    character(len=*), parameter :: flags = 'gcc -march=rv64im_zifencei -mabi=lp64 -nostdlib '// &
        '-static -Wl,-Ttext=0x80200000 -Wl,--no-relax -Wl,--no-warn-rwx-segments '
    integer, parameter :: program_count = 40, instruction_count = 400
    character(len=:), allocatable :: tools
    integer :: commands, failed, status

    if (works('command -v qemu-riscv64 && command -v riscv64-elf-gcc')) then
        tools = 'riscv64-elf-'
    else if (works('command -v qemu-riscv64 && command -v riscv64-unknown-elf-gcc')) then
        tools = 'riscv64-unknown-elf-'
    else
        print '(a)', 'NOT run: needs qemu-riscv64, and riscv64-elf-gcc or riscv64-unknown-elf-gcc'
        call get_environment_variable('CI', status=status)
        if (status == 0) error stop 1
        stop
    end if
    call run('mkdir -p '//folder)
    call build_simulator()
    failed = 0
    call test_official()
    call test_random()
    if (failed > 0) error stop 1

contains

    subroutine build_simulator()
        type(system) :: machine
        type(circuit) :: c

        machine%words = 67108864
        machine%counts = .true.
        call elaborate(machine, 'fortcpu', c)
        call write_fortran(c, folder//'/fortcpu_sim.f90', pause='attention')
        call run('gfortran -O1 -fwrapv -J'//folder//' '//folder//'/fortcpu_sim.f90 sim/run.f90 -o '// &
            folder//'/run')
    end subroutine build_simulator

    subroutine test_official()
        character(len=*), parameter :: sources = 'build/riscv-tests-'//official_commit
        character(len=200) :: source
        integer :: list, status, count

        if (.not. works('test -f '//sources//'/complete')) then
            call run('rm -rf '//sources//' && git init -q '//sources//' && cd '//sources// &
                ' && git fetch -q --depth 1 '//official//' '//official_commit// &
                ' && git -c advice.detachedHead=false checkout -q FETCH_HEAD && touch complete')
        end if
        call run('ls '//sources//'/isa/rv64ui/*.S '//sources//'/isa/rv64um/*.S > '//folder//'/official')
        open (newunit=list, file=folder//'/official', status='old', action='read')
        call begin_commands()
        count = 0
        do
            read (list, '(a)', iostat=status) source
            if (status /= 0) exit
            count = count + 1
            ! The number of the failed test, 165 if there is none
            write (commands, '(a)') 'name='//folder//'/$(basename '//trim(source)//' .S); '// &
                tools//flags//'-Wl,-N -Itest/environment -I'//sources//'/isa/macros/scalar '// &
                trim(source)//' -o $name && '//image('$name')//' && { '//simulate('$name', '1000000')// &
                'result=$(od -An -tu1 $name.out | tr -d " "); [ "$result" = 165 ] || '// &
                '{ echo "$name: test $result failed"; false; }; }'
        end do
        close (list)
        if (count <= 60) error stop 'too few official tests'
        call run_commands(count, 'official tests')
    end subroutine test_official

    subroutine test_random()
        character(len=100) :: name
        integer :: seed

        call begin_commands()
        do seed = 1, program_count
            write (name, '(a,i0)') folder//'/random_', seed
            call write_random_program(trim(name)//'.S', seed, instruction_count)
            ! Register 1 to 29 and the memory do not depend on where the program ends.
            write (commands, '(a)') 'name='//trim(name)//'; for system in simulated linux; do '// &
                tools//flags//'-Wl,-Tdata=0x80210000 $name.S test/environment/finish_$system.S '// &
                '-o $name.$system || exit 1; done; '//image('$name.simulated')// &
                ' && qemu-riscv64 $name.linux > $name.expected && [ -s $name.expected ] && { '// &
                simulate('$name.simulated', '10000000')//'cmp $name.expected $name.simulated.out; }'
        end do
        call run_commands(program_count, 'random programs, compared with qemu-riscv64')
    end subroutine test_random

    function image(program) result(command)
        character(len=*), intent(in) :: program
        character(len=:), allocatable :: command

        command = tools//'objcopy -O binary '//program//' '//program//'.bin'
    end function image

    ! What the simulator sends decides, not its status
    function simulate(program, cycles) result(command)
        character(len=*), intent(in) :: program, cycles
        character(len=:), allocatable :: command

        command = folder//'/run '//program//'.bin '//program//'.out '//cycles//' 2> /dev/null; '
    end function simulate

    subroutine begin_commands()
        open (newunit=commands, file=folder//'/commands', status='replace', action='write')
    end subroutine begin_commands

    ! Runs the lines of the file, eight at a time
    subroutine run_commands(count, what)
        integer, intent(in) :: count
        character(len=*), intent(in) :: what

        close (commands)
        if (works('tr "\n" "\0" < '//folder//'/commands | xargs -0 -n 1 -P 8 sh -c')) then
            print '(i0,1x,a)', count, what
        else
            print '(a)', what//': failed'
            failed = failed + 1
        end if
    end subroutine run_commands

    subroutine run(command)
        character(len=*), intent(in) :: command

        if (.not. works(command)) then
            print '(a)', 'failed: '//command
            error stop 1
        end if
    end subroutine run

    logical function works(command)
        character(len=*), intent(in) :: command
        integer :: status, started

        call execute_command_line(command, exitstat=status, cmdstat=started)
        works = status == 0 .and. started == 0
    end function works
end program instructions
