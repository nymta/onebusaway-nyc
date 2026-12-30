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
package org.onebusaway.nyc.transit_data_federation.impl.vtw;

import java.io.BufferedReader;
import java.io.InputStreamReader;
import java.net.MalformedURLException;
import java.net.URL;
import java.text.SimpleDateFormat;
import java.util.*;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.ScheduledFuture;
import java.util.stream.Collectors;

import javax.annotation.PostConstruct;
import javax.annotation.PreDestroy;
import javax.xml.bind.JAXBContext;

import com.amazonaws.util.json.JSONArray;
import com.amazonaws.util.json.JSONException;
import com.amazonaws.util.json.JSONObject;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.joda.time.DateTime;
import org.joda.time.LocalDate;
import org.onebusaway.container.refresh.Refreshable;
import org.onebusaway.gtfs.model.AgencyAndId;
import org.onebusaway.nyc.transit_data_federation.impl.util.TcipUtil;
import org.onebusaway.nyc.transit_data_federation.services.vtw.VehiclePulloutService;
import org.onebusaway.nyc.util.configuration.ConfigurationService;
import org.onebusaway.nyc.util.impl.S3Utility;
import org.onebusaway.nyc.util.impl.UrlUtility;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.scheduling.concurrent.ThreadPoolTaskScheduler;

import tcip_final_4_0_0.*;

public class VehiclePulloutServiceImpl implements VehiclePulloutService {

  /** If the S3 file is older than this, no vehicle has an assigned block. */
  private static final int MAX_FILE_AGE_MINUTES = 30;

  /** How long to keep a block from an earlier service date after its scheduled pull-in, in case the bus is late. */
  private static final int LATE_PULL_IN_HOURS = 1;

  private JAXBContext context = null;

  private static Logger _log = LoggerFactory.getLogger(VehiclePulloutServiceImpl.class);

  private ScheduledFuture<?> _updateTask = null;

  private boolean _enabled;

  private ObjectMapper _mapper;

  private String dataPath;

  private String s3Password;

  private String s3Username;


  @Autowired
  private ThreadPoolTaskScheduler _taskScheduler;

  private ConfigurationService _configurationService;

  private TcipUtil _tcipUtil;

  private Map<AgencyAndId, SCHPullInOutInfo> _vehicleIdToPullouts = new ConcurrentHashMap<>(10000);

  private Map<AgencyAndId, DateTime> _vehicleIdToScheduledPullIn = new HashMap<>();

  /** Null if the pull-outs are not from S3. */
  private volatile DateTime _fileModifiedTime = null;

  @Autowired
  public void setTcipUtil(TcipUtil tcipUtil){
    _tcipUtil = tcipUtil;
  }

  @Autowired
  public void setConfigurationService(ConfigurationService configurationService) {
    this._configurationService = configurationService;
    configChanged();
  }

  public void setDataPath(String dataPath){
    this.dataPath = dataPath;
  }

  public String getDataPath(){
    return dataPath;
  }

  public URL getUrl() {
    try {
      return new URL(dataPath);
    } catch (MalformedURLException e) {
      _log.error("Unable to reach vehicle pipo service URL {}", dataPath, e);
      _enabled = false;
      return null;
    }
  }

  public String getS3Path() {
    return dataPath;
  }

  public boolean getEnabled(){
    return _enabled;
  }

  public void setEnabled(boolean enabled) {
    _enabled = enabled;
  }

  public Map<AgencyAndId, SCHPullInOutInfo> getVehicleIdToPullouts(){
    return _vehicleIdToPullouts;
  }

  @PostConstruct
  public void setup(){
    startUpdateProcess();
  }

  @Refreshable(dependsOn = {"tdm.vehiclePipoRefreshInterval", "tdm.vehiclePipoServiceEnabled", "tdm.vehiclePipoUrl"})
  private void configChanged() {
    String url = _configurationService.getConfigurationValueAsString("tdm.vehiclePipoUrl", null);
    Integer updateIntervalSecs = _configurationService.getConfigurationValueAsInteger("tdm.vehiclePipoRefreshInterval", null);
    _enabled = Boolean.parseBoolean(_configurationService.getConfigurationValueAsString("tdm.vehiclePipoServiceEnabled", "false"));
    setDataPath(url);
    s3Username = System.getProperty("YardTrek.pipoAccessKey");
    if(s3Username==null){
      s3Username = System.getenv("YardTrek.pipoAccessKey");
    }
    s3Password = System.getProperty("YardTrek.pipoSecretKey");
    if(s3Password==null){
      s3Password = System.getenv("YardTrek.pipoSecretKey");
    }

    if (updateIntervalSecs != null) {
      setUpdateFrequency(updateIntervalSecs);
    } else {
      cancelTask();
    }
  }

  private void cancelTask(){
    if(_updateTask != null){
      _updateTask.cancel(true);
    }
  }

  private void startUpdateProcess() {
    Integer updateIntervalSecs = _configurationService.getConfigurationValueAsInteger("tdm.vehiclePipoRefreshInterval", 60);
    if (_updateTask==null) {
      setUpdateFrequency(updateIntervalSecs);
    }
  }

  @SuppressWarnings("unchecked")
  private void setUpdateFrequency(int seconds) {
    cancelTask();
    if(_enabled){
      _updateTask = _taskScheduler.scheduleWithFixedDelay(new UpdateThread(), seconds * 1000);
    }
  }

  private class UpdateThread extends TimerTask {
    @Override
    public void run() {
      try {
        getAndRefreshData();
      } catch (Exception e) {
        _log.error("refreshData() failed: " + e.getMessage());
        e.printStackTrace();
      }
    }
  }

  private S3Utility createS3Utility() {
    return new S3Utility(s3Username,s3Password,S3Utility.getBucketFromS3Path(getDataPath()));
  }

  public String getDataFromS3() {
    S3Utility s3Utility = createS3Utility();
    String json = new BufferedReader(new InputStreamReader(s3Utility.get(S3Utility.getKeyFromS3Path(getS3Path()))))
            .lines().collect(Collectors.joining("\n"));
    StringBuilder builder = new StringBuilder();
    builder.append("{\"data\":");
    builder.append(json);
    builder.append("}");
    json = builder.toString();
    return json;
  }

  public void refreshDataFromJson(String json) throws JSONException {
    refreshDataFromJson(json, new DateTime());
  }

  void refreshDataFromJson(String json, DateTime now) throws JSONException {
    Map<AgencyAndId, SCHPullInOutInfo> updatedVehicleIdToPullouts = new ConcurrentHashMap<>(10000);
    Map<AgencyAndId, DateTime> updatedVehicleIdToScheduledPullIn = new HashMap<>();
    Set<LocalDate> serviceDates = new HashSet<>();
    JSONObject jsonObject = new JSONObject(json);
    ObaSchPullOutList pullOutList = new ObaSchPullOutList();
    SchPullOutList.PullOuts pullOuts = new SchPullOutList.PullOuts();
    pullOutList.setPullOuts(pullOuts);
    JSONArray dataList = jsonObject.getJSONArray("data");
    for(int i =0; i< dataList.length(); i++){
      JSONObject datum = dataList.getJSONObject(i);
      LocalDate serviceDate = LocalDate.parse(datum.getString("date"));
      serviceDates.add(serviceDate);
      if (datum.isNull("busnumber") || datum.isNull("blockID")) {
        continue;
      }
      SCHPullInOutInfo info = new SCHPullInOutInfo();
      SCHBlockIden block = new SCHBlockIden();
      block.setId(datum.getString("blockID"));
      info.setBlock(block);
      CPTTransitFacilityIden garage = new CPTTransitFacilityIden();
      garage.setAgdesig(datum.getString("authid"));
      info.setGarage(garage);
      CPTVehicleIden vehicle = new CPTVehicleIden();
      vehicle.setId(datum.getString("busnumber"));
      info.setVehicle(vehicle);

      SimpleDateFormat simpleDateFormat = new SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SXXX");
//      info.setTime(simpleDateFormat.format(datum.getString("timestamp")));
      info.setTime(DateTime.parse(datum.getString("schedpo")));
      info.setDate(serviceDate);

      String agencyId = info.getGarage().getAgdesig();
      String vehicleId = info.getVehicle().getId();
      if(updatedVehicleIdToPullouts.get(new AgencyAndId(agencyId, vehicleId))!=null){
        SCHPullInOutInfo otherInfo = updatedVehicleIdToPullouts.get(new AgencyAndId(agencyId, vehicleId));
        if(otherInfo.getTime().isAfter(info.getTime())){
          continue;
        }
      }
      updatedVehicleIdToPullouts.put(new AgencyAndId(agencyId, vehicleId),info);
      updatedVehicleIdToScheduledPullIn.put(new AgencyAndId(agencyId, vehicleId), DateTime.parse(datum.getString("schedpi")));
    }

    // At midnight, the file is replaced with the new day's pull-outs. Some buses are still running blocks from the
    // previous day, so keep those blocks until the buses are due back at the depot.
    for (Map.Entry<AgencyAndId, DateTime> entry : _vehicleIdToScheduledPullIn.entrySet()) {
      AgencyAndId vehicleId = entry.getKey();
      SCHPullInOutInfo previous = _vehicleIdToPullouts.get(vehicleId);
      if (previous != null && !updatedVehicleIdToPullouts.containsKey(vehicleId) && !serviceDates.contains(previous.getDate())
          && now.isBefore(entry.getValue().plusHours(LATE_PULL_IN_HOURS))) {
        updatedVehicleIdToPullouts.put(vehicleId, previous);
        updatedVehicleIdToScheduledPullIn.put(vehicleId, entry.getValue());
      }
    }
    _vehicleIdToPullouts = updatedVehicleIdToPullouts;
    _vehicleIdToScheduledPullIn = updatedVehicleIdToScheduledPullIn;
  }

  public void getAndRefreshData() throws Exception {
    if(S3Utility.isS3Path(getDataPath())){
      DateTime modifiedTime = new DateTime(createS3Utility().getLastModified(S3Utility.getKeyFromS3Path(getS3Path())));
      refreshDataFromJson(getDataFromS3());
      setFileModifiedTime(modifiedTime);
    }
    else{
      String xml = UrlUtility.readAsString(getUrl());
      ObaSchPullOutList schPulloutList = _tcipUtil.getFromXml(xml);
      try {
        processVehiclePipoList(schPulloutList);
      } catch (Exception e) {
        _log.error("Unable to process vehicle pipo information", e);
        throw e;
      }
    }


  }

  public void processVehiclePipoList(ObaSchPullOutList schPulloutList){
    if(!_enabled){
      return;
    }
    Map<AgencyAndId, SCHPullInOutInfo> updatedVehicleIdToPullouts = new ConcurrentHashMap<>(10000);
    String errorCode = schPulloutList.getErrorCode();
    if (errorCode != null && !errorCode.equals("0")){
      if (errorCode.equalsIgnoreCase("1")) {
        _log.warn("Pullout list contained no pullouts.");
        return;
      }
      String message = "Pullout list API returned error " + errorCode + ", description: " + schPulloutList.getErrorDescription();
      _log.error(message);
      throw new RuntimeException(message);
    }
    List<SCHPullInOutInfo> pulloutList = schPulloutList.getPullOuts().getPullOut();
    for (SCHPullInOutInfo pullInOutInfo: pulloutList) {
      String agencyId = pullInOutInfo.getGarage().getAgdesig();
      String vehicleId = pullInOutInfo.getVehicle().getId();
      if(agencyId == null || vehicleId == null){
        _log.warn("Unable to add pipo info, missing agencyId {} or vehicleId {}", agencyId, vehicleId);
        continue;
      }
      updatedVehicleIdToPullouts.put(new AgencyAndId(agencyId, vehicleId), pullInOutInfo);
    }
    _vehicleIdToPullouts = updatedVehicleIdToPullouts;
  }

  @Override
  public String getAssignedBlockId(AgencyAndId vehicleId) {
//    if this is the only method that works great

    if(!_enabled){
      return null;
    }
    SCHPullInOutInfo info = getVehiclePullout(vehicleId);
    String agency = vehicleId.getAgencyId();
    if (info==null || info.getBlock()==null || agency == null) {
      return null;
    }
    return info.getBlock().getId();
  }

  @Override
  public SCHPullInOutInfo getVehiclePullout(AgencyAndId vehicle) {
    if (!_enabled || vehicle==null || isFileTooOld())
      return null;
    return _vehicleIdToPullouts.get(vehicle);
  }

  void setFileModifiedTime(DateTime fileModifiedTime) {
    _fileModifiedTime = fileModifiedTime;
  }

  private boolean isFileTooOld() {
    return _fileModifiedTime != null && _fileModifiedTime.plusMinutes(MAX_FILE_AGE_MINUTES).isBeforeNow();
  }

  @PreDestroy
  public void destroy() {
    _log.info("destroy");
    if (_taskScheduler != null) {
      _taskScheduler.shutdown();
    }
  }

}
