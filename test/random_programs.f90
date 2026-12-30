! A random RV64IM program in assembly language. It ends with the registers and the
! memory it used at the label state, 768 bytes.
module random_programs
    use, intrinsic :: iso_fortran_env, only: int64
    implicit none
    private
    public :: write_random_program

    character(len=*), parameter :: register_ops(*) = [character(len=6) :: &
        'add', 'sub', 'sll', 'slt', 'sltu', 'xor', 'srl', 'sra', 'or', 'and', &
        'addw', 'subw', 'sllw', 'srlw', 'sraw', 'mul', 'mulh', 'mulhsu', 'mulhu', &
        'div', 'divu', 'rem', 'remu', 'mulw', 'divw', 'divuw', 'remw', 'remuw']
    character(len=*), parameter :: immediate_ops(*) = [character(len=5) :: &
        'addi', 'slti', 'sltiu', 'xori', 'ori', 'andi', 'addiw']
    character(len=*), parameter :: shift_ops(*) = [character(len=5) :: &
        'slli', 'srli', 'srai', 'slliw', 'srliw', 'sraiw']
    character(len=*), parameter :: load_ops(*) = [character(len=3) :: &
        'lb', 'lh', 'lw', 'ld', 'lbu', 'lhu', 'lwu']
    character(len=*), parameter :: store_ops(*) = [character(len=2) :: &
        'sb', 'sh', 'sw', 'sd']
    character(len=*), parameter :: branch_ops(*) = [character(len=4) :: &
        'beq', 'bne', 'blt', 'bge', 'bltu', 'bgeu']
    character(len=*), parameter :: corners(*) = [character(len=18) :: &
        '0', '1', '-1', '0x8000000000000000', '0x7fffffffffffffff', &
        '0xffffffff80000000', '0x7fffffff', '0x80000000', '0xffffffff']
    integer(int64) :: random
    integer :: unit, open_label

contains

    subroutine write_random_program(file, seed, count)
        character(len=*), intent(in) :: file
        integer, intent(in) :: seed, count
        integer :: i

        random = seed*2654435761_int64 + 88172645463325252_int64
        open_label = 0
        open (newunit=unit, file=file, status='replace', action='write')
        write (unit, '(a)') '.option norelax', '.option norvc', '.globl _start, state', '_start:', &
            ' la x31, state + 512'
        do i = 1, 29
            write (unit, '(a,i0,a,i0,a)') ' ld x', i, ', ', 8*i - 512, '(x31)'
        end do
        write (unit, '(a)') ' li x30, 3', 'again:'
        do i = 1, count
            ! Forward jumps skip up to three of the following instructions.
            if (open_label > 0) then
                open_label = open_label - 1
                if (open_label == 0) write (unit, '(a)') '1:'
            end if
            call put_instruction()
        end do
        if (open_label > 0) write (unit, '(a)') '1:'
        write (unit, '(a)') ' addi x30, x30, -1', ' beqz x30, 2f', ' j again', '2:'
        do i = 1, 30
            write (unit, '(a,i0,a,i0,a)') ' sd x', i, ', ', 8*i - 512, '(x31)'
        end do
        write (unit, '(a)') ' j finish', '.data', '.align 3', 'state:'
        do i = 1, 96
            if (below(3) == 0) then
                write (unit, '(a)') ' .dword '//trim(corners(1 + below(size(corners))))
            else
                write (unit, '(a,i0)') ' .dword ', next_random()
            end if
        end do
        close (unit)
    end subroutine write_random_program

    subroutine put_instruction()
        integer :: kind

        kind = below(100)
        if (kind < 8 .and. open_label == 0) then
            ! Multiply and divide unchanged first values, which use all 64 bits.
            write (unit, '(a,i0,a)') ' ld x5, ', 8*below(29) - 504, '(x31)'
            write (unit, '(a,i0,a)') ' ld x6, ', 8*below(29) - 504, '(x31)'
            write (unit, '(1x,a,a,i0,a)') trim(register_ops(16 + below(13))), ' x', target(), &
                ', x5, x6'
        else if (kind < 40) then
            write (unit, '(1x,a,3(a,i0))') trim(register_ops(1 + below(size(register_ops)))), &
                ' x', target(), ', x', source(), ', x', source()
        else if (kind < 52) then
            write (unit, '(1x,a,3(a,i0))') trim(immediate_ops(1 + below(size(immediate_ops)))), &
                ' x', target(), ', x', source(), ', ', below(4096) - 2048
        else if (kind < 60) then
            write (unit, '(1x,a,3(a,i0))') trim(shift_ops(1 + below(size(shift_ops)))), &
                ' x', target(), ', x', source(), ', ', below(32)
        else if (kind < 63) then
            write (unit, '(1x,a,3(a,i0))') trim(shift_ops(1 + below(3))), &
                ' x', target(), ', x', source(), ', ', 32 + below(32)
        else if (kind < 75) then
            write (unit, '(1x,a,2(a,i0),a)') trim(load_ops(1 + below(size(load_ops)))), &
                ' x', target(), ', ', below(240) - 256, '+256(x31)'
        else if (kind < 87) then
            write (unit, '(1x,a,2(a,i0),a)') trim(store_ops(1 + below(size(store_ops)))), &
                ' x', source(), ', ', below(240) - 256, '+256(x31)'
        else if (kind < 90) then
            write (unit, '(a,i0,a,i0)') ' lui x', target(), ', ', below(1048576)
        else if (kind < 92) then
            write (unit, '(a,i0,a,i0)') ' auipc x', target(), ', ', below(1048576)
        else if (open_label > 0) then
            write (unit, '(a)') ' fence.i'
        else if (kind < 97) then
            write (unit, '(1x,a,2(a,i0),a)') trim(branch_ops(1 + below(size(branch_ops)))), &
                ' x', source(), ', x', source(), ', 1f'
            open_label = 2 + below(3)
        else if (kind < 98) then
            write (unit, '(a,i0,a)') ' jal x', target(), ', 1f'
            open_label = 2 + below(3)
        else
            ! The lowest bit of the sum is ignored.
            write (unit, '(a)') ' la x29, 1f'
            write (unit, '(a,i0,a,i0,a)') ' jalr x', target(), ', ', below(2), '(x29)'
            open_label = 2 + below(3)
        end if
    end subroutine put_instruction

    ! Mostly few registers, so that instructions depend on the ones before them.
    integer function target()
        target = 5 + below(4)
        if (below(3) == 0) target = below(30)
    end function target

    integer function source()
        source = target()
    end function source

    integer function below(limit)
        integer, intent(in) :: limit

        below = int(modulo(shiftr(next_random(), 7), int(limit, int64)))
    end function below

    integer(int64) function next_random()
        random = ieor(random, shiftl(random, 13))
        random = ieor(random, shiftr(random, 7))
        random = ieor(random, shiftl(random, 17))
        next_random = random
    end function next_random
end module random_programs
