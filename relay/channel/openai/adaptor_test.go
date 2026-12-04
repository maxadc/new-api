package openai

import (
	"net/http"
	"net/http/httptest"
	"testing"

	"github.com/QuantumNous/new-api/constant"
	relaycommon "github.com/QuantumNous/new-api/relay/common"
	"github.com/gin-gonic/gin"
	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
)

func TestSetupRequestHeaderOpenCodeGoSession(t *testing.T) {
	tests := []struct {
		name             string
		channelType      int
		tokenId          int
		clientSession    string
		wantSession      string
		wantUserAgentSet bool
	}{
		{
			name:             "passthrough client session",
			channelType:      constant.ChannelTypeOpenCodeGo,
			tokenId:          7,
			clientSession:    "ses_abc123",
			wantSession:      "ses_abc123",
			wantUserAgentSet: true,
		},
		{
			name:             "fallback to token session",
			channelType:      constant.ChannelTypeOpenCodeGo,
			tokenId:          42,
			wantSession:      "new-api-token-42",
			wantUserAgentSet: true,
		},
		{
			name:             "fallback to shared session without token",
			channelType:      constant.ChannelTypeOpenCodeGo,
			tokenId:          0,
			wantSession:      "new-api-shared-session",
			wantUserAgentSet: true,
		},
		{
			name:        "other channel types get no opencode headers",
			channelType: constant.ChannelTypeOpenAI,
			tokenId:     7,
		},
	}

	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			c, _ := gin.CreateTestContext(httptest.NewRecorder())
			c.Request = httptest.NewRequest(http.MethodPost, "/v1/chat/completions", nil)
			if tc.clientSession != "" {
				c.Request.Header.Set("x-opencode-session", tc.clientSession)
			}

			info := &relaycommon.RelayInfo{
				TokenId: tc.tokenId,
				ChannelMeta: &relaycommon.ChannelMeta{
					ChannelType: tc.channelType,
					ApiKey:      "oc_sk_test",
				},
			}

			header := http.Header{}
			require.NoError(t, (&Adaptor{}).SetupRequestHeader(c, &header, info))

			if tc.wantSession == "" {
				assert.Empty(t, header.Get("x-opencode-session"))
				assert.NotEqual(t, "new-api/1.0 (+https://github.com/QuantumNous/new-api)", header.Get("User-Agent"))
				return
			}
			assert.Equal(t, tc.wantSession, header.Get("x-opencode-session"))
			assert.Equal(t, "new-api/1.0 (+https://github.com/QuantumNous/new-api)", header.Get("User-Agent"))
			assert.Equal(t, "Bearer oc_sk_test", header.Get("Authorization"))
		})
	}
}
