"""
Meridian Health MedTriage - Pipeline runner tests.

Focuses on stream_pipeline behavior that the Streamlit UI relies on.
"""

from unittest.mock import patch

from core.pipeline import stream_pipeline


class TestStreamPipeline:
    """Regression tests for streamed state updates."""

    @patch("core.pipeline._write_log")
    @patch("core.pipeline.triage_app")
    def test_stream_updates_include_context_fields(self, mock_triadge_app, _mock_write_log):
        mock_triadge_app.stream.return_value = iter([
            {
                "security_in": {
                    "injection_score": 0.95,
                    "injection_reason": "test reason",
                }
            }
        ])

        updates = list(stream_pipeline("test prompt", patient_id="PAT-123"))

        assert len(updates) == 1
        node_name, state_update = updates[0]
        assert node_name == "security_in"
        assert state_update["ticket_id"].startswith("MT-")
        assert state_update["patient_id"] == "PAT-123"
        assert "submitted_at" in state_update
        assert state_update["injection_score"] == 0.95
