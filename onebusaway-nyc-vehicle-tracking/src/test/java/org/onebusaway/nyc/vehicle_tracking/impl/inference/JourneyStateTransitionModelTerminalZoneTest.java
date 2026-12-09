package org.onebusaway.nyc.vehicle_tracking.impl.inference;

import static org.junit.Assert.assertNull;
import static org.junit.Assert.assertSame;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

import java.util.Collections;

import org.junit.Test;
import org.onebusaway.geospatial.model.CoordinatePoint;
import org.onebusaway.transit_data_federation.services.blocks.ScheduledBlockLocation;
import org.onebusaway.transit_data_federation.services.transit_graph.BlockStopTimeEntry;
import org.onebusaway.transit_data_federation.services.transit_graph.BlockTripEntry;
import org.onebusaway.transit_data_federation.services.transit_graph.StopEntry;
import org.onebusaway.transit_data_federation.services.transit_graph.StopTimeEntry;
import org.onebusaway.transit_data_federation.services.transit_graph.TripEntry;

public class JourneyStateTransitionModelTerminalZoneTest {

  private static final double ZONE_M = 250;

  // Arriving trip ends 1000 m along the block; its first stop is far away, the next trip's
  // first stop is TERMINAL.
  private static final CoordinatePoint FAR_START = new CoordinatePoint(40.70, -73.95);
  private static final CoordinatePoint TERMINAL = new CoordinatePoint(40.7372, -73.9557);

  private final BlockTripEntry arriving = trip(FAR_START, 0, 1000);
  private final BlockTripEntry departing = trip(TERMINAL, 1000, 5000);

  {
    when(arriving.getNextTrip()).thenReturn(departing);
  }

  @Test
  public void startOfTripNearItsFirstStop() {
    assertSame(departing, zoneTrip(departing, 1000, TERMINAL));
  }

  @Test
  public void endOfArrivingTripNearNextFirstStop() {
    assertSame(departing, zoneTrip(arriving, 900, TERMINAL));
  }

  @Test
  public void passByMidTripIsOutsideTheZone() {
    // 600 m left on the arriving trip, though the GPS is at the next trip's first stop.
    assertNull(zoneTrip(arriving, 400, TERMINAL));
  }

  @Test
  public void farFromTheNextFirstStopIsOutsideTheZone() {
    assertNull(zoneTrip(arriving, 900, new CoordinatePoint(40.7472, -73.9557)));
  }

  private BlockTripEntry zoneTrip(BlockTripEntry active, double distanceAlongBlock, CoordinatePoint gps) {
    final ScheduledBlockLocation location = mock(ScheduledBlockLocation.class);
    when(location.getActiveTrip()).thenReturn(active);
    when(location.getDistanceAlongBlock()).thenReturn(distanceAlongBlock);
    return JourneyStateTransitionModel.getTerminalZoneTrip(location, gps, ZONE_M);
  }

  private static BlockTripEntry trip(CoordinatePoint firstStop, double startAlongBlock, double length) {
    final StopEntry stop = mock(StopEntry.class);
    when(stop.getStopLocation()).thenReturn(firstStop);
    final StopTimeEntry stopTime = mock(StopTimeEntry.class);
    when(stopTime.getStop()).thenReturn(stop);
    final BlockStopTimeEntry blockStopTime = mock(BlockStopTimeEntry.class);
    when(blockStopTime.getStopTime()).thenReturn(stopTime);
    final TripEntry tripEntry = mock(TripEntry.class);
    when(tripEntry.getTotalTripDistance()).thenReturn(length);

    final BlockTripEntry trip = mock(BlockTripEntry.class);
    when(trip.getStopTimes()).thenReturn(Collections.singletonList(blockStopTime));
    when(trip.getDistanceAlongBlock()).thenReturn(startAlongBlock);
    when(trip.getTrip()).thenReturn(tripEntry);
    return trip;
  }
}
