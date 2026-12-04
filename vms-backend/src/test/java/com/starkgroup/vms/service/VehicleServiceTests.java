package com.starkgroup.vms.service;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.sql.SQLIntegrityConstraintViolationException;
import java.util.Optional;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.orm.ObjectOptimisticLockingFailureException;

import com.starkgroup.vms.dto.VehicleRequest;
import com.starkgroup.vms.dto.VehicleResponse;
import com.starkgroup.vms.entity.Vehicle;
import com.starkgroup.vms.entity.VehicleStatus;
import com.starkgroup.vms.entity.VehicleType;
import com.starkgroup.vms.exception.DuplicateVehicleNumberException;
import com.starkgroup.vms.exception.StaleVehicleException;
import com.starkgroup.vms.exception.UnknownCompanyException;
import com.starkgroup.vms.repository.CompanyRepository;
import com.starkgroup.vms.repository.DocumentRepository;
import com.starkgroup.vms.repository.MaintenanceRepository;
import com.starkgroup.vms.repository.VehicleAssignmentRepository;
import com.starkgroup.vms.repository.VehicleRepository;

/** Focused unit tests for the duplicate Vehicle Number rule. No database involved. */
class VehicleServiceTests {

	private final VehicleRepository repository = mock(VehicleRepository.class);
	private final CompanyRepository companies = mock(CompanyRepository.class);
	private final VehicleService service = new VehicleService(repository, companies, mock(VehicleAssignmentRepository.class),
			mock(MaintenanceRepository.class), mock(DocumentRepository.class), mock(AuditLog.class));

	/** Every test vehicle uses "Stark Logistics" except where a test says otherwise. */
	@BeforeEach
	void knownCompanies() {
		when(companies.findCanonicalName("Stark Logistics")).thenReturn(Optional.of("Stark Logistics"));
	}

	private static VehicleRequest request(String number) {
		return request(number, 0L);
	}

	private static VehicleRequest request(String number, Long version) {
		return new VehicleRequest(number, "Stark Logistics", VehicleType.TRUCK, "Tata", "LPT 1613",
				VehicleStatus.ACTIVE, version);
	}

	private static Vehicle existing() {
		return Vehicle.create("OLD-1", "Stark Motors", VehicleType.CAR, "Toyota", "Premio", VehicleStatus.ACTIVE);
	}

	@Test
	void createRejectsExistingVehicleNumber() {
		when(repository.existsByVehicleNumber("DHAKA METRO-GA-11-2345")).thenReturn(true);

		assertThatThrownBy(() -> service.create(request("DHAKA METRO-GA-11-2345")))
				.isInstanceOf(DuplicateVehicleNumberException.class)
				.hasMessage("Vehicle number DHAKA METRO-GA-11-2345 is already registered");
		verify(repository, never()).saveAndFlush(any());
	}

	@Test
	void createRejectsACompanyThatIsNotInTheList() {
		VehicleRequest request = new VehicleRequest("KA-09", "Stark Bakery", VehicleType.TRUCK, "Tata", "LPT 1613",
				VehicleStatus.ACTIVE, null);
		when(companies.findCanonicalName("Stark Bakery")).thenReturn(Optional.empty());

		assertThatThrownBy(() -> service.create(request)).isInstanceOf(UnknownCompanyException.class);
		verify(repository, never()).saveAndFlush(any());
	}

	@Test
	void companyIsStoredWithTheSpellingOfTheList() {
		// MySQL matches names case-insensitively; the stored value must still be the list's spelling.
		when(companies.findCanonicalName("stark logistics")).thenReturn(Optional.of("Stark Logistics"));
		when(repository.saveAndFlush(any())).thenAnswer(call -> call.getArgument(0));
		VehicleRequest request = new VehicleRequest("KA-10", "stark logistics", VehicleType.TRUCK, "Tata", "LPT 1613",
				VehicleStatus.ACTIVE, null);

		assertThat(service.create(request).company()).isEqualTo("Stark Logistics");
	}

	@Test
	void createRejectsDuplicateWrittenDifferently() {
		// Same plate typed in lower case with extra spaces is still a duplicate.
		when(repository.existsByVehicleNumber("DHAKA METRO-GA-11-2345")).thenReturn(true);

		assertThatThrownBy(() -> service.create(request("  dhaka   metro-ga-11-2345 ")))
				.isInstanceOf(DuplicateVehicleNumberException.class);
		verify(repository, never()).saveAndFlush(any());
	}

	@Test
	void createSavesNewVehicleWithNormalizedNumber() {
		when(repository.existsByVehicleNumber("KA-01 AB 1234")).thenReturn(false);
		when(repository.saveAndFlush(any())).thenAnswer(call -> call.getArgument(0));

		VehicleResponse saved = service.create(request(" ka-01  ab 1234"));

		assertThat(saved.vehicleNumber()).isEqualTo("KA-01 AB 1234");
	}

	@Test
	void createTurnsDatabaseUniqueViolationIntoDuplicateError() {
		// Race: two requests pass the check at the same time; the database key catches the second.
		when(repository.existsByVehicleNumber(any())).thenReturn(false);
		when(repository.saveAndFlush(any())).thenThrow(new DataIntegrityViolationException("insert failed",
				new SQLIntegrityConstraintViolationException(
						"Duplicate entry 'KA-01' for key 'vehicles.uk_vehicles_vehicle_number'")));

		assertThatThrownBy(() -> service.create(request("KA-01")))
				.isInstanceOf(DuplicateVehicleNumberException.class);
	}

	@Test
	void otherDatabaseErrorsAreNotReportedAsDuplicates() {
		when(repository.existsByVehicleNumber(any())).thenReturn(false);
		when(repository.saveAndFlush(any())).thenThrow(new DataIntegrityViolationException("insert failed",
				new SQLIntegrityConstraintViolationException("Column 'brand' cannot be null")));

		assertThatThrownBy(() -> service.create(request("KA-01")))
				.isInstanceOf(DataIntegrityViolationException.class);
	}

	@Test
	void updateRejectsNumberUsedByAnotherVehicle() {
		when(repository.findById(1L)).thenReturn(Optional.of(existing()));
		when(repository.existsByVehicleNumberAndIdNot("TAKEN-1", 1L)).thenReturn(true);

		assertThatThrownBy(() -> service.update(1L, request("taken-1")))
				.isInstanceOf(DuplicateVehicleNumberException.class);
		verify(repository, never()).saveAndFlush(any());
	}

	@Test
	void updateMayKeepItsOwnNumber() {
		when(repository.findById(1L)).thenReturn(Optional.of(existing()));
		when(repository.existsByVehicleNumberAndIdNot("MINE-1", 1L)).thenReturn(false);
		when(repository.saveAndFlush(any())).thenAnswer(call -> call.getArgument(0));

		assertThat(service.update(1L, request("MINE-1")).vehicleNumber()).isEqualTo("MINE-1");
	}

	@Test
	void updateRejectsMissingVersion() {
		when(repository.findById(1L)).thenReturn(Optional.of(existing()));

		assertThatThrownBy(() -> service.update(1L, request("MINE-1", null)))
				.isInstanceOf(StaleVehicleException.class);
		verify(repository, never()).saveAndFlush(any());
	}

	@Test
	void updateRejectsAVersionThatIsNotTheCurrentOne() {
		when(repository.findById(1L)).thenReturn(Optional.of(existing())); // current version is 0

		assertThatThrownBy(() -> service.update(1L, request("MINE-1", 7L)))
				.isInstanceOf(StaleVehicleException.class)
				.hasMessage("Vehicle 1 was changed by someone else. Reload it and try again.");
		verify(repository, never()).saveAndFlush(any());
	}

	@Test
	void changeDuringSaveIsReportedAsStaleNotAsServerError() {
		// Race: both requests read version 0; the database lets only one UPDATE ... WHERE version = 0 win.
		when(repository.findById(1L)).thenReturn(Optional.of(existing()));
		when(repository.existsByVehicleNumberAndIdNot(any(), any())).thenReturn(false);
		when(repository.saveAndFlush(any())).thenThrow(new ObjectOptimisticLockingFailureException(Vehicle.class, 1L));

		assertThatThrownBy(() -> service.update(1L, request("MINE-1")))
				.isInstanceOf(StaleVehicleException.class);
	}
}
