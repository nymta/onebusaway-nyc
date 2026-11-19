package org.onebusaway.nyc.presentation.impl.realtime;

import uk.org.siri.siri.MonitoredCallStructure;
import uk.org.siri.siri.MonitoredVehicleJourneyStructure;
import uk.org.siri.siri.OnwardCallStructure;
import uk.org.siri.siri.ProgressStatusEnumeration;

/**
 * Stops the predictions feed marks SKIPPED: the bus will not serve them.
 * <p>
 * A skipped stop's prediction has no times, which the expected-time logic would show as "now". So
 * the call builders give a skipped call no expected times and mark it CANCELLED. Vehicle monitoring
 * then drops skipped onward calls. Stop monitoring drops them too and hides a visit whose own stop is
 * skipped; a stop monitoring request with showCancelled keeps both, still marked.
 * <p>
 * Without showCancelled nothing else marks a call CANCELLED, so the mark alone identifies a skipped
 * call. SiriSupportV2 does the same for SIRI v2.
 */
public final class SkippedStopSupport {

    private SkippedStopSupport() {
    }

    public static boolean isSkipped(SiriSupportPredictionTimepointRecord prediction) {
        return prediction != null
                && prediction.getTimepointPredictionRecord() != null
                && prediction.getTimepointPredictionRecord().isSkipped();
    }

    public static void markSkipped(OnwardCallStructure call) {
        call.setArrivalStatus(ProgressStatusEnumeration.CANCELLED);
        call.setDepartureStatus(ProgressStatusEnumeration.CANCELLED);
    }

    public static void markSkipped(MonitoredCallStructure call) {
        call.setArrivalStatus(ProgressStatusEnumeration.CANCELLED);
        call.setDepartureStatus(ProgressStatusEnumeration.CANCELLED);
    }

    /** True when the monitored call is marked skipped. Use only without showCancelled, which also marks cancelled trips. */
    public static boolean hasSkippedMonitoredCall(MonitoredVehicleJourneyStructure journey) {
        return journey != null
                && journey.getMonitoredCall() != null
                && journey.getMonitoredCall().getArrivalStatus() == ProgressStatusEnumeration.CANCELLED;
    }

    /** Removes the onward calls marked skipped. Use only without showCancelled (see the class comment). */
    public static void removeSkippedOnwardCalls(MonitoredVehicleJourneyStructure journey) {
        if (journey == null || journey.getOnwardCalls() == null) {
            return;
        }
        journey.getOnwardCalls().getOnwardCall()
                .removeIf(call -> call.getArrivalStatus() == ProgressStatusEnumeration.CANCELLED);
    }
}
