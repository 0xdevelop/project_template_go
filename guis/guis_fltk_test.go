//go:build gui

package guis

import (
	"testing"

	"github.com/0xdevelop/project_template_go/ability"
	"github.com/0xdevelop/project_template_go/api/api_supported_methods"
)

func TestGUICheckAPIUsesRegisteredTest(t *testing.T) {
	api_supported_methods.SupportedMethodsSetup()
	t.Cleanup(api_supported_methods.SupportedMethodsSetup)
	if guiCheckAPI(t.Context()) {
		t.Fatal("unregistered method reported success")
	}
	ability.LoadAbilityAPIMethods()
	if !guiCheckAPI(t.Context()) {
		t.Fatal("registered test failed")
	}
}
