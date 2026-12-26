! Writes the system as Fortran for simulation and as Verilog for other tools:
!     fortcpu FOLDER WORDS [counts]
! WORDS is the size of the memory in units of 8 bytes. With counts it counts events.
program fortcpu
    use forthdl
    use fortcpu_system, only: system
    implicit none

    type(system) :: machine
    type(circuit) :: c
    character(len=200) :: folder, argument

    call get_command_argument(1, folder)
    call get_command_argument(2, argument)
    if (argument == '') error stop 'usage: fortcpu FOLDER WORDS [counts]'
    read (argument, *) machine%words
    call get_command_argument(3, argument)
    machine%counts = argument == 'counts'
    call elaborate(machine, 'fortcpu', c)
    call write_fortran(c, trim(folder)//'/fortcpu_sim.f90', pause='attention')
    call write_verilog(c, trim(folder)//'/fortcpu.v')
end program fortcpu
