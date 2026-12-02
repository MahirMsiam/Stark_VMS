package com.starkgroup.vms.validation;

import java.lang.annotation.Documented;
import java.lang.annotation.ElementType;
import java.lang.annotation.Retention;
import java.lang.annotation.RetentionPolicy;
import java.lang.annotation.Target;

import jakarta.validation.Constraint;
import jakarta.validation.Payload;

/** A date whose year is within [min, max]. Keeps absurd dates (year 9999) away from the database's DATE range. */
@Documented
@Constraint(validatedBy = YearBetweenValidator.class)
@Target({ ElementType.FIELD, ElementType.RECORD_COMPONENT, ElementType.PARAMETER })
@Retention(RetentionPolicy.RUNTIME)
public @interface YearBetween {

	int min();

	int max();

	String message() default "Year is out of range";

	Class<?>[] groups() default {};

	Class<? extends Payload>[] payload() default {};
}
