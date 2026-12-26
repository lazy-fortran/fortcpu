! RV64IM in three stages: fetch, execute, write back. There are no traps: ecall and
! every other system instruction halts, a fence does nothing.
!
! Both memory ports take an address and answer in the next cycle with the aligned 8
! bytes around it. An access that crosses 8 bytes takes two cycles.
module fortcpu_core
    use, intrinsic :: iso_fortran_env, only: int64
    use forthdl
    use fortcpu_muldiv, only: muldiv
    implicit none
    private
    public :: core

    type, extends(component) :: core
        ! In
        type(signal) :: instructions, loaded
        ! Out
        type(signal) :: next_pc, address, load, store, data, bytes, halted
        type(signal) :: done, taken, load_wait, crossing ! events to count
    contains
        procedure :: build
    end type core

contains

    subroutine build(self)
        class(core), intent(inout) :: self
        type(muldiv) :: unit
        type(memory) :: x
        type(register) :: pc, valid, second, first
        type(register) :: w_writes, w_rd, w_value, w_load, w_f3, w_low, w_second
        type(wire) :: stall
        type(signal) :: ins, op, rd, f3, rs1, rs2, imm, offset, upper
        type(signal) :: is_load, is_store, is_branch, is_jal, is_jalr, is_muldiv
        type(signal) :: reg_op, word, a, b, c, n, sign, right, less, less_signed
        type(signal) :: sum, link, target, holds, hazard, r, w, lanes, crosses

        ! Fetch
        pc = register('pc', 64, reset=int(z'80200000', int64))
        valid = register('valid', 1)
        stall = wire('stall', 1)
        ins = named('ins', merge(self%instructions%bits(63, 32), &
            self%instructions%bits(31, 0), pc%bit(2)))

        ! Decode
        op = named('op', ins%bits(6, 2))
        rd = ins%bits(11, 7)
        f3 = named('f3', ins%bits(14, 12))
        rs1 = ins%bits(19, 15)
        rs2 = ins%bits(24, 20)
        is_load = op == 0
        is_store = op == 8
        is_branch = op == 24
        is_jalr = op == 25
        is_jal = op == 27
        reg_op = op == 12 .or. op == 14
        word = op == 6 .or. op == 14
        is_muldiv = reg_op .and. ins%bit(25)
        imm = named('imm', extend(signed(ins%bits(31, 25)// &
            merge(ins%bits(11, 7), rs2, is_store)), 64))
        offset = named('offset', extend(signed(merge( &
            ins%bits(19, 12)//ins%bit(20)//ins%bits(30, 21), &
            extend(signed(ins%bit(31)), 8)//ins%bit(7)//ins%bits(30, 25)// &
            ins%bits(11, 8), is_jal)//constant(0, 1)), 64))
        upper = extend(signed(ins%bits(31, 12)//constant(0, 12)), 64)

        ! Registers. x0 is never written and keeps the 0 it starts with.
        x = memory('x', 32, 64)
        w_writes = register('w_writes', 1)
        w_rd = register('w_rd', 5)
        w_load = register('w_load', 1)
        w_f3 = register('w_f3', 3)
        w_low = register('w_low', 3)
        w_second = register('w_second', 1)
        w_value = register('w_value', 64)
        first = register('first', 64)

        ! Write back. Lanes of an access that crossed come from the first 8 bytes.
        first%next = self%loaded
        lanes = shiftl(constant(255, 8), w_low) .and. extend(signed(w_second), 8)
        w = rotate_right(merge_bytes(first, self%loaded, lanes), w_low)
        w = choose(w_f3, [extend(signed(w%bits(7, 0)), 64), &
            extend(signed(w%bits(15, 0)), 64), extend(signed(w%bits(31, 0)), 64), w, &
            extend(w%bits(7, 0), 64), extend(w%bits(15, 0), 64), &
            extend(w%bits(31, 0), 64), w])
        w = named('w', merge(w, w_value, w_load))
        call x%write(w_rd, w, w_writes)

        ! Operands. A result is used at once, a loaded value one cycle later.
        a = named('a', merge(w_value, x%read(rs1), w_writes .and. rs1 == w_rd))
        b = named('b', merge(w_value, x%read(rs2), w_writes .and. rs2 == w_rd))
        hazard = named('hazard', valid .and. w_load .and. w_writes .and. &
            (rs1 == w_rd .or. rs2 == w_rd))

        ! Arithmetic. A negative number is shifted right with all bits inverted.
        c = named('c', merge(b, imm, reg_op .or. is_branch))
        n = named('n', (c%bit(5) .and. .not. word)//c%bits(4, 0))
        sign = extend(signed(ins%bit(30) .and. merge(a%bit(31), a%bit(63), word)), 64)
        right = merge(sign%bits(63, 32), a%bits(63, 32), word)//a%bits(31, 0)
        right = sign .neqv. shiftr(right .neqv. sign, n)
        less = named('less', a < c)
        less_signed = named('less_signed', signed(a) < signed(c))
        r = choose(f3, [merge(a - c, a + c, reg_op .and. ins%bit(30)), shiftl(a, n), &
            extend(less_signed, 64), extend(less, 64), a .neqv. c, right, a .or. c, &
            a .and. c])

        ! Multiply and divide
        unit%a = a
        unit%b = b
        unit%f3 = f3
        unit%word = word
        unit%enable = valid .and. is_muldiv .and. .not. hazard
        call place(unit, 'muldiv')
        r = merge(unit%result, r, is_muldiv)

        ! Jumps
        holds = merge(merge(less, less_signed, f3%bit(1)), a == b, f3%bit(2)) &
            .neqv. f3%bit(0)
        self%taken = named('taken', valid .and. .not. hazard .and. &
            (is_jal .or. is_jalr .or. (is_branch .and. holds)))
        sum = named('sum', a + imm)
        link = named('link', pc + 4)
        target = merge(sum%bits(63, 1)//constant(0, 1), pc + offset, is_jalr)
        self%halted = named('is_system', valid .and. op == 28)
        self%next_pc = merge(target, link, self%taken)
        self%next_pc = named('next_pc', merge(pc, self%next_pc, &
            stall .or. self%halted .or. .not. valid))
        pc%next = self%next_pc
        valid%next = 1

        ! Loads and stores. The second half of a crossing access follows in its own cycle.
        second = register('second', 1)
        lanes = choose(f3%bits(1, 0), [constant(1, 16), constant(3, 16), &
            constant(15, 16), constant(255, 16)])
        lanes = named('lanes', shiftl(lanes, sum%bits(2, 0)))
        crosses = named('crosses', valid .and. .not. hazard .and. &
            (is_load .or. is_store) .and. lanes%bits(15, 8) /= 0)
        second%next = crosses .and. .not. second
        self%address = named('address', merge(sum%bits(63, 3) + 1, sum%bits(63, 3), &
            second)//sum%bits(2, 0))
        self%load = valid .and. is_load .and. .not. hazard
        self%store = valid .and. is_store .and. .not. hazard
        self%bytes = merge(lanes%bits(15, 8), lanes%bits(7, 0), second)
        self%data = named('data', rotate_right(b, -sum%bits(2, 0)))

        ! Result
        stall%value = hazard .or. (unit%enable .and. .not. unit%ready) .or. &
            (crosses .and. .not. second)
        self%done = named('done', valid .and. .not. stall)
        self%load_wait = hazard
        self%crossing = second
        r = merge(upper, r, op == 13)
        r = merge(pc + upper, r, op == 5)
        r = merge(link, r, is_jal .or. is_jalr)
        w_value%next = merge(extend(signed(r%bits(31, 0)), 64), r, word)
        w_writes%next = self%done .and. rd /= 0 .and. &
            .not. (is_store .or. is_branch .or. op == 3 .or. op == 28)
        w_rd%next = rd
        w_load%next = is_load
        w_f3%next = f3
        w_low%next = sum%bits(2, 0)
        w_second%next = second
    end subroutine build

    type(signal) function rotate_right(v, bytes) result(r)
        class(signal), intent(in) :: v, bytes

        r = merge(v%bits(31, 0)//v%bits(63, 32), v, bytes%bit(2))
        r = merge(r%bits(15, 0)//r%bits(63, 16), r, bytes%bit(1))
        r = merge(r%bits(7, 0)//r%bits(63, 8), r, bytes%bit(0))
    end function rotate_right

    ! Byte k of a where lanes has bit k, otherwise of b.
    type(signal) function merge_bytes(a, b, lanes) result(r)
        class(signal), intent(in) :: a, b, lanes
        integer :: k

        r = merge(a%bits(7, 0), b%bits(7, 0), lanes%bit(0))
        do k = 1, 7
            r = merge(a%bits(8*k + 7, 8*k), b%bits(8*k + 7, 8*k), lanes%bit(k))//r
        end do
    end function merge_bytes
end module fortcpu_core
