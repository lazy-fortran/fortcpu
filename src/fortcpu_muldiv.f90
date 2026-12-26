! Multiplication and division, one bit per cycle, on magnitudes. The operands must stay
! until ready, 65 cycles after enable.
module fortcpu_muldiv
    use forthdl
    implicit none
    private
    public :: muldiv

    type, extends(component) :: muldiv
        type(signal) :: enable, a, b, f3, word    ! in
        type(signal) :: ready, result             ! out
    contains
        procedure :: build
    end type muldiv

contains

    subroutine build(self)
        class(muldiv), intent(inout) :: self
        type(register) :: busy, step, high, low
        type(signal) :: divides, a, b, a_signed, b_signed, a_negative, b_negative
        type(signal) :: rest, fits, sum, carry, negative, quotient, product, remainder

        ! Magnitudes and signs
        divides = named('divides', self%f3%bit(2))
        a_signed = merge(.not. self%f3%bit(0), self%f3%bits(1, 0) /= 3, divides)
        b_signed = merge(.not. self%f3%bit(0), .not. self%f3%bit(1), divides)
        a = operand(self%a, a_signed)
        b = operand(self%b, b_signed)
        a_negative = named('a_negative', a_signed .and. a%bit(63))
        b_negative = named('b_negative', b_signed .and. b%bit(63))
        a = named('a', merge(-a, a, a_negative))
        b = named('b', merge(-b, b, b_negative))

        ! One step: division moves bits from low to high, multiplication back.
        busy = register('busy', 1)
        step = register('step', 7)
        high = register('high', 64)
        low = register('low', 64)
        self%ready = named('ready', busy .and. step == 0)
        busy%next = self%enable .and. .not. self%ready
        step%next = merge(step - 1, constant(64, 7), busy)
        rest = named('rest', high%bits(62, 0)//low%bit(63))
        fits = named('fits', rest >= b)
        sum = named('sum', high + merge(b, 0, low%bit(0)))
        carry = sum < high
        high%next = merge(merge(merge(rest - b, rest, fits), &
            carry//sum%bits(63, 1), divides), 0, busy)
        low%next = merge(merge(low%bits(62, 0)//fits, &
            sum%bit(0)//low%bits(63, 1), divides), a, busy)

        ! Signs. A quotient by 0 has all bits set, whatever the sign.
        negative = (a_negative .neqv. b_negative) .and. .not. (divides .and. b == 0)
        quotient = merge(-low, low, negative)
        product = merge((.not. high) + extend(low == 0, 64), high, negative)
        remainder = merge(-high, high, a_negative)
        self%result = named('result', merge(merge(remainder, quotient, self%f3%bit(1)), &
            merge(quotient, product, self%f3 == 0), divides))

    contains

        type(signal) function operand(value, is_signed)
            type(signal), intent(in) :: value, is_signed

            operand = extend(signed(is_signed .and. value%bit(31)), 32)
            operand = merge(operand, value%bits(63, 32), self%word)//value%bits(31, 0)
        end function operand

    end subroutine build
end module fortcpu_muldiv
