/**
 * Copyright (C) 2026 Metropolitan Transportation Authority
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

import static org.junit.Assert.assertEquals;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

import java.util.Collections;
import java.util.HashSet;
import java.util.Set;

import org.junit.Before;
import org.junit.Test;
import org.junit.runner.RunWith;
import org.mockito.InjectMocks;
import org.mockito.Mock;
import org.mockito.runners.MockitoJUnitRunner;
import org.onebusaway.gtfs.model.AgencyAndId;
import org.onebusaway.transit_data_federation.services.blocks.BlockCalendarService;
import org.onebusaway.transit_data_federation.services.blocks.BlockInstance;
import org.onebusaway.transit_data_federation.services.transit_graph.BlockEntry;
import org.onebusaway.transit_data_federation.services.transit_graph.TransitGraphDao;

@RunWith(MockitoJUnitRunner.class)
public class BlocksFromObservationServiceImplTest {

  private static final AgencyAndId BLOCK_ID = new AgencyAndId("MTA NYCT", "CA_BLOCK_1");
  private static final long NOW = 1798646400000L;
  private static final long MINUTE = 60 * 1000;

  @Mock
  private TransitGraphDao transitGraphDao;
  @Mock
  private BlockCalendarService activeCalendarService;
  @Mock
  private Observation observation;

  @InjectMocks
  private BlocksFromObservationServiceImpl service = new BlocksFromObservationServiceImpl();

  private final BlockInstance blockInstance = mock(BlockInstance.class);

  @Before
  public void setup() {
    when(observation.getTime()).thenReturn(NOW);
    when(observation.getAssignedBlockId()).thenReturn("MTA NYCT_CA_BLOCK_1");
    when(transitGraphDao.getBlockEntryForId(BLOCK_ID)).thenReturn(mock(BlockEntry.class));
    when(activeCalendarService.getActiveBlocks(BLOCK_ID, NOW - 30 * MINUTE, NOW + 60 * MINUTE)).thenReturn(
        Collections.singletonList(blockInstance));
  }

  private Set<BlockInstance> potentialBlocks() {
    Set<BlockInstance> blocks = new HashSet<BlockInstance>();
    service.determinePotentialBlocksForObservation(observation, blocks);
    return blocks;
  }

  @Test
  public void testIncludesAssignedBlockWithoutSignCodeOrRun() {
    assertEquals(Collections.singleton(blockInstance), potentialBlocks());
  }

  @Test
  public void testExcludesAssignedBlockThatIsNotActive() {
    when(activeCalendarService.getActiveBlocks(BLOCK_ID, NOW - 30 * MINUTE, NOW + 60 * MINUTE)).thenReturn(
        Collections.<BlockInstance> emptyList());
    assertEquals(Collections.emptySet(), potentialBlocks());
  }

  @Test
  public void testExcludesAssignedBlockThatIsNotInTheBundle() {
    when(transitGraphDao.getBlockEntryForId(BLOCK_ID)).thenReturn(null);
    assertEquals(Collections.emptySet(), potentialBlocks());
  }

  @Test
  public void testNoAssignedBlock() {
    when(observation.getAssignedBlockId()).thenReturn(null);
    assertEquals(Collections.emptySet(), potentialBlocks());
  }
}
