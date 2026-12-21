# STATUS: Transcribed (from the text of the "Mise en place de Docker et Tomcat" lab report).
# Commands in the order of the report. They were typed one by one, not run as a script.
docker pull hello-world
docker run hello-world
docker ps
docker images
docker search hello-world
docker search tomcat
docker pull tomcat
docker images
docker run -d -p 3355:8080 --name tomcat01 tomcat
docker exec -it tomcat01 /bin/bash
#   inside the container:
#   cp -r webapps.dist/* webapps/
#   exit
docker container ls
docker container stop tomcat01
docker container rm tomcat01
docker container ls
