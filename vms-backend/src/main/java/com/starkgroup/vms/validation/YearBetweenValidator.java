package com.starkgroup.vms.validation;

import java.time.LocalDate;

import jakarta.validation.ConstraintValidator;
import jakarta.validation.ConstraintValidatorContext;

public class YearBetweenValidator implements ConstraintValidator<YearBetween, LocalDate> {

	private int min;
	private int max;

	@Override
	public void initialize(YearBetween constraint) {
		this.min = constraint.min();
		this.max = constraint.max();
	}

	/** null is valid here: "required" is a separate rule (@NotNull). */
	@Override
	public boolean isValid(LocalDate value, ConstraintValidatorContext context) {
		return value == null || (value.getYear() >= min && value.getYear() <= max);
	}
}
