package main

import (
	"fmt"
	"log"
	"os"

	"github.com/ccbuddy/server/pkg/utils"
)

func main() {
	password := os.Getenv("ADMIN_PASSWORD")
	if password == "" {
		log.Fatal("Set ADMIN_PASSWORD first")
	}
	hash, err := utils.HashPassword(password)
	if err != nil {
		log.Fatal(err)
	}
	fmt.Println(hash)
}
