/**
 * Copyright (C) 2011 Metropolitan Transportation Authority
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *         http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

package org.onebusaway.nyc.vehicle_tracking.impl.inference;

import static org.junit.Assert.assertTrue;
import static org.junit.Assert.assertFalse;
import static org.mockito.Matchers.anyDouble;
import static org.mockito.Matchers.anyListOf;
import static org.mockito.Matchers.anyLong;
import static org.mockito.Matchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

import java.util.Collections;

import org.junit.Test;
import org.junit.runner.RunWith;
import org.mockito.InjectMocks;
import org.mockito.Mock;
import org.mockito.runners.MockitoJUnitRunner;
import org.onebusaway.geospatial.model.CoordinatePoint;
import org.onebusaway.gtfs.model.AgencyAndId;
import org.onebusaway.nyc.transit_data.services.NycTransitDataService;
import org.onebusaway.nyc.transit_data_federation.bundle.tasks.stif.model.RunTripEntry;
import org.onebusaway.nyc.transit_data_federation.services.nyc.DestinationSignCodeService;
import org.onebusaway.nyc.transit_data_federation.services.nyc.RunService;
import org.onebusaway.nyc.vehicle_tracking.model.NycRawLocationRecord;
import org.onebusaway.transit_data_federation.impl.transit_graph.BlockTripEntryImpl;
import org.onebusaway.transit_data_federation.impl.transit_graph.TripEntryImpl;
import org.onebusaway.transit_data_federation.model.ShapePoints;
import org.onebusaway.transit_data_federation.services.blocks.BlockCalendarService;
import org.onebusaway.transit_data_federation.services.blocks.BlockIndexService;
import org.onebusaway.transit_data_federation.services.blocks.BlockInstance;
import org.onebusaway.transit_data_federation.services.blocks.BlockLayoverIndex;
import org.onebusaway.transit_data_federation.services.blocks.BlockTripIndex;
import org.onebusaway.transit_data_federation.services.blocks.FrequencyBlockTripIndex;
import org.onebusaway.transit_data_federation.services.blocks.ScheduledBlockLocation;
import org.onebusaway.transit_data_federation.services.blocks.ScheduledBlockLocationService;
import org.onebusaway.transit_data_federation.services.shapes.ShapePointService;
import org.onebusaway.transit_data_federation.services.transit_graph.BlockConfigurationEntry;
import org.onebusaway.transit_data_federation.services.transit_graph.BlockEntry;
import org.onebusaway.transit_data_federation.services.transit_graph.BlockTripEntry;
import org.onebusaway.transit_data_federation.services.transit_graph.RouteCollectionEntry;
import org.onebusaway.transit_data_federation.services.transit_graph.TransitGraphDao;
import org.onebusaway.transit_data_federation.services.transit_graph.TripEntry;

import org.locationtech.jts.geom.Coordinate;

@RunWith(MockitoJUnitRunner.class)
public class BlockStateServiceTest {

  private static final AgencyAndId ROUTE_ID = new AgencyAndId("1", "route");
  private static final int NOON_SECONDS = 12 * 60 * 60;

  @Mock
  private TransitGraphDao transitGraphDao;
  @Mock
  private ShapePointService shapePointService;
  @Mock
  private BlockIndexService blockIndexService;
  @Mock
  private BlockCalendarService blockCalendarService;
  @Mock
  private ScheduledBlockLocationService scheduledBlockLocationService;
  @Mock
  private RunService runService;
  @Mock
  private DestinationSignCodeService destinationSignCodeService;
  @Mock
  private NycTransitDataService nycTransitDataService;

  @InjectMocks
  BlockStateService service = new BlockStateService();

  @Test
  public void testDetourCheckingValid() throws Exception {
	  ShapePoints shapePoints = new ShapePoints();
	  shapePoints.setShapeId(new AgencyAndId("1", "1"));

	  double [] lats = new double[3];
	  lats[0] = 40.729389;
	  lats[1] = 40.72843;
	  lats[2] = 40.727129;
	  shapePoints.setLats(lats);

	  double [] lons = new double[3];
	  lons[0] = -73.978093;
	  lons[1] = -73.975689;
	  lons[2] = -73.972578;
	  shapePoints.setLons(lons);

	  service.addShapeToDetourGeometryMap(shapePoints);	
	  
	  BlockTripEntryImpl trip = new BlockTripEntryImpl();
	  TripEntryImpl trip2 = new TripEntryImpl();
	  trip2.setShapeId(new AgencyAndId("1", "1"));
	  trip.setTrip(trip2);
	  
	  assertTrue(service.locationIsEligibleForDetour((BlockTripEntry)trip, new CoordinatePoint(40.726901,-73.980389)));
  }

  @Test
  public void testDetourCheckingNotValid() throws Exception {
	  ShapePoints shapePoints = new ShapePoints();
	  shapePoints.setShapeId(new AgencyAndId("1", "1"));

	  double [] lats = new double[3];
	  lats[0] = 40.729389;
	  lats[1] = 40.72843;
	  lats[2] = 40.727129;
	  shapePoints.setLats(lats);

	  double [] lons = new double[3];
	  lons[0] = -73.978093;
	  lons[1] = -73.975689;
	  lons[2] = -73.972578;
	  shapePoints.setLons(lons);
	  
	  service.addShapeToDetourGeometryMap(shapePoints);	
	  
	  BlockTripEntryImpl trip = new BlockTripEntryImpl();
	  TripEntryImpl trip2 = new TripEntryImpl();
	  trip2.setShapeId(new AgencyAndId("1", "1"));
	  trip.setTrip(trip2);
	  
	  assertFalse(service.locationIsEligibleForDetour((BlockTripEntry)trip, new CoordinatePoint(40.671785,-73.959274)));
  }

  @Test
  public void observationWithin60MetersOfShapeMatchesBlock() throws Exception {
    setUpBlockOnDiagonalShape();

    // About 50 m from the shape
    assertFalse(service.getBlockStatesForObservation(observationAt(40.729308, -73.976615)).isEmpty());
  }

  @Test
  public void observationBeyond60MetersOfShapeDoesNotMatchBlock() throws Exception {
    setUpBlockOnDiagonalShape();

    // About 70 m from the shape, but still inside the bounding box search
    assertTrue(service.getBlockStatesForObservation(observationAt(40.729467, -73.976504)).isEmpty());
  }

  private void setUpBlockOnDiagonalShape() throws Exception {
    AgencyAndId blockId = new AgencyAndId("1", "block");
    AgencyAndId shapeId = new AgencyAndId("1", "shape");

    ShapePoints shapePoints = new ShapePoints();
    shapePoints.setShapeId(shapeId);
    shapePoints.setLats(new double[] {40.729389, 40.72843, 40.727129});
    shapePoints.setLons(new double[] {-73.978093, -73.975689, -73.972578});
    shapePoints.setDistTraveled(new double[] {0, 229, 529});
    when(shapePointService.getShapePointsForShapeId(shapeId)).thenReturn(shapePoints);

    RouteCollectionEntry routeCollection = mock(RouteCollectionEntry.class);
    when(routeCollection.getId()).thenReturn(ROUTE_ID);
    TripEntry trip = mock(TripEntry.class);
    when(trip.getId()).thenReturn(new AgencyAndId("1", "trip"));
    when(trip.getShapeId()).thenReturn(shapeId);
    when(trip.getRouteCollection()).thenReturn(routeCollection);
    BlockTripEntry blockTrip = mock(BlockTripEntry.class);
    when(blockTrip.getTrip()).thenReturn(trip);

    BlockEntry block = mock(BlockEntry.class);
    BlockConfigurationEntry blockConfig = mock(BlockConfigurationEntry.class);
    when(block.getId()).thenReturn(blockId);
    when(block.getConfigurations()).thenReturn(Collections.singletonList(blockConfig));
    when(blockConfig.getBlock()).thenReturn(block);
    when(blockConfig.getTrips()).thenReturn(Collections.singletonList(blockTrip));
    when(transitGraphDao.getAllBlocks()).thenReturn(Collections.singletonList(block));

    when(blockCalendarService.getActiveBlocksInTimeRange(
        anyListOf(BlockTripIndex.class), anyListOf(BlockLayoverIndex.class),
        anyListOf(FrequencyBlockTripIndex.class), anyLong(), anyLong()))
        .thenReturn(Collections.singletonList(new BlockInstance(blockConfig, 0)));

    ScheduledBlockLocation location = new ScheduledBlockLocation();
    location.setActiveTrip(blockTrip);
    location.setLocation(new CoordinatePoint(40.72891, -73.976891));
    location.setScheduledTime(NOON_SECONDS);
    when(scheduledBlockLocationService.getScheduledBlockLocationFromDistanceAlongBlock(
        eq(blockConfig), anyDouble())).thenReturn(location);

    RunTripEntry runTrip = mock(RunTripEntry.class);
    when(runTrip.getTripEntry()).thenReturn(trip);
    when(runService.getRunTripEntriesForTripAndTime(trip, NOON_SECONDS))
        .thenReturn(Collections.singletonList(runTrip));
    when(destinationSignCodeService.getDestinationSignCodeForTripId(trip.getId())).thenReturn("1234");

    service.setObservationCache(new ObservationCache());
    service.setup();
  }

  private Observation observationAt(double lat, double lon) {
    NycRawLocationRecord record = new NycRawLocationRecord();
    record.setVehicleId(new AgencyAndId("1", "vehicle"));
    record.setLatitude(lat);
    record.setLongitude(lon);
    RunResults noRuns = new RunResults(null, Collections.<String> emptySet(), null,
        Collections.<AgencyAndId> emptySet());
    return new Observation(NOON_SECONDS * 1000L, record, "1234", false, false, false, true, null,
        Collections.singleton(ROUTE_ID), noRuns, null, false);
  }

}
